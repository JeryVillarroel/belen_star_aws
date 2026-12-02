'use strict';
// Doble en memoria de una conexión oracledb. Interpreta las sentencias de sql.js por identificador.
// Semántica: MERGE condicional (t.LAST_SEQ < s.LAST_SEQ, o GREATEST en FORCE), reemplazo de hijas y tombstone.

const sql = require('../../lambdas/shared/oracleSync/sql');

const keyOf = (obj, cols) => cols.map((c) => String(obj[c.toLowerCase()])).join('\u0001');
const upperRow = (binds) => { const r = {}; for (const k of Object.keys(binds)) r[k.toUpperCase()] = binds[k]; return r; };

class FakeOracle {
  constructor() {
    this.tables = new Map(); // nombre -> Map(pk -> fila en MAYÚSCULAS)
    this.log = [];           // identificadores ejecutados
    this._snapshot = null;
    this.failOn = null;      // (id, binds) => Error | undefined, para inyectar fallos
  }

  _t(name) {
    if (!this.tables.has(name)) this.tables.set(name, new Map());
    return this.tables.get(name);
  }

  _begin() { if (!this._snapshot) this._snapshot = structuredClone(this.tables); }

  rows(table) { return Array.from(this._t(table).values()); }
  get(table, ...keyParts) { return this._t(table).get(keyParts.map(String).join('\u0001')); }

  // Consultas de solo lectura del monitor (V_SYNC_STATUS, V_CASE_SUMMARY, SYNC_ERROR_LOG).
  // Filas sembradas con claves en MAYÚSCULAS vía seedMonitor(table, rows). Valida los binds nombrados como oracledb.
  seedMonitor(table, rows) { this._mon = this._mon || {}; this._mon[table] = rows.map((r) => ({ ...r })); }

  _monitor(text, binds, options) {
    const m = /\bFROM\s+(V_SYNC_STATUS|V_CASE_SUMMARY|SYNC_ERROR_LOG)\b/.exec(text);
    if (!m) return null;
    const table = m[1];
    const b = binds || {};
    // Cada :nombre (repetido o no) debe existir en binds y no puede sobrar ninguno.
    const names = new Set((text.match(/:([a-z_]+)/g) || []).map((s) => s.slice(1)));
    for (const n of names) if (!(n in b)) throw Object.assign(new Error(`NJS-098: bind ${n} ausente`), { code: 'NJS-098' });
    for (const k of Object.keys(b)) if (!names.has(k)) throw Object.assign(new Error(`NJS-044: bind ${k} sobrante`), { code: 'NJS-044' });
    this.monitorLog = this.monitorLog || [];
    this.monitorLog.push({ table, text, binds: { ...b }, options });
    if (this.failMonitor) throw this.failMonitor;
    if (this.hangMonitor) return new Promise(() => {});
    let rows = ((this._mon && this._mon[table]) || []).map((r) => ({ ...r }));
    if (table === 'V_SYNC_STATUS') {
      rows.sort((x, y) => String(x.ENTITY).localeCompare(String(y.ENTITY)));
    } else if (table === 'V_CASE_SUMMARY') {
      if ('status' in b) rows = rows.filter((r) => r.STATUS === b.status);
      if ('cursor' in b) rows = rows.filter((r) => String(r.CASE_ID) < String(b.cursor));
      rows.sort((x, y) => (String(x.CASE_ID) < String(y.CASE_ID) ? 1 : -1));
    } else {
      const all = (this._mon && this._mon[table]) || [];
      if ('state' in b) rows = rows.filter((r) => r.STATE === b.state);
      if ('cursor' in b) {
        const cur = all.find((r) => r.ERROR_ID === b.cursor);
        rows = cur ? rows.filter((r) => r.CREATED_AT < cur.CREATED_AT || (r.CREATED_AT === cur.CREATED_AT && r.ERROR_ID < b.cursor)) : [];
      }
      rows.sort((x, y) => (x.CREATED_AT === y.CREATED_AT ? y.ERROR_ID - x.ERROR_ID : (x.CREATED_AT < y.CREATED_AT ? 1 : -1)));
    }
    if ('limit' in b) rows = rows.slice(0, b.limit);
    const asObject = options && options.outFormat === 4002;
    if (asObject) return { rows };
    const cols = rows.length ? Object.keys(rows[0]) : [];
    return { rows: rows.map((r) => cols.map((c) => r[c])) };
  }

  async execute(text, binds, options) {
    const mon = this._monitor(text, binds, options);
    if (mon) return mon;
    const id = sql.idOf(text);
    if (!id) throw new Error('FakeOracle: sentencia no reconocida');
    const b = binds || {};
    if (this.failOn) { const e = this.failOn(id, b); if (e) throw e; }
    this._begin();
    this.log.push(id);
    const m = sql.META[id];
    const t = this._t(m.table);
    if (m.op === 'MERGE') return this._merge(m, t, b);
    if (m.op === 'DELETE_CHILDREN') {
      let n = 0;
      for (const [k, r] of Array.from(t.entries())) {
        if (m.parent.every((c) => String(r[c]) === String(b[c.toLowerCase()]))) { t.delete(k); n++; }
      }
      return { rowsAffected: n };
    }
    if (m.op === 'TOMBSTONE_CHILDREN') {
      let n = 0;
      for (const r of t.values()) {
        if (m.parent.every((c) => String(r[c]) === String(b[c.toLowerCase()]))) {
          r.IS_DELETED = 'Y'; r.DELETED_AT = b.deleted_at; n++;
        }
      }
      return { rowsAffected: n };
    }
    // INSERT_CHILD
    const pk = keyOf(b, m.keys);
    if (t.has(pk)) throw Object.assign(new Error('ORA-00001: unique constraint violated'), { code: 'ORA-00001', errorNum: 1 });
    t.set(pk, upperRow(b));
    return { rowsAffected: 1 };
  }

  async executeMany(text, list) {
    let n = 0;
    for (const b of list || []) n += (await this.execute(text, b)).rowsAffected;
    return { rowsAffected: n };
  }

  _merge(m, t, b) {
    const pk = keyOf(b, m.keys);
    const cur = t.get(pk);
    if (!cur) {
      t.set(pk, upperRow(b));
      return { rowsAffected: 1 };
    }
    if (m.force) {
      const keep = BigInt(cur.LAST_SEQ) > BigInt(b.last_seq) ? cur.LAST_SEQ : b.last_seq;
      t.set(pk, Object.assign(upperRow(b), { LAST_SEQ: String(keep) }));
      return { rowsAffected: 1 };
    }
    if (BigInt(cur.LAST_SEQ) < BigInt(b.last_seq)) {
      t.set(pk, upperRow(b));
      return { rowsAffected: 1 };
    }
    return { rowsAffected: 0 };
  }

  async commit() { this._snapshot = null; }
  async rollback() { if (this._snapshot) { this.tables = this._snapshot; this._snapshot = null; } }
  async close() {}
}

module.exports = { FakeOracle };
