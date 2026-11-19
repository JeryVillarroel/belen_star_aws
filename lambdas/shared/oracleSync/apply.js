'use strict';
// Aplicación de filas a Oracle. Recibe una conexión (oracledb o FakeOracle) y filas de transform.toRows.
// applyRow no confirma: la transacción la controlan applyBatch (una para todo el lote) y applyOne (una por registro).

const sql = require('./sql');

const PARENT_BIND = {
  cases: (main) => ({ case_id: main.CASE_ID }),
  sightings: (main) => ({ sighting_id: main.SIGHTING_ID }),
  history: () => ({}),
};

function modeOf(opts) {
  const m = opts && opts.mode;
  if (m === undefined || m === 'STREAM') return 'STREAM';
  if (m === 'FORCE') return 'FORCE';
  throw new Error(`Modo de aplicación desconocido: ${String(m)}`);
}

async function run(conn, id, binds) {
  return conn.execute(sql.getStatement(id), binds);
}

async function runMany(conn, id, list) {
  if (!list.length) return;
  await conn.executeMany(sql.getStatement(id), list);
}

/**
 * Aplica una fila (tabla principal e hijas) sin confirmar la transacción.
 * @param {object} row  resultado de toRows (table, main, children)
 * @param {{mode?: 'STREAM'|'FORCE'}} opts
 * @returns {Promise<{applied: boolean, stale: boolean}>}
 */
async function applyRow(conn, row, opts) {
  const mode = modeOf(opts);
  const source = row.table;
  const main = row.main;
  const res = await run(conn, sql.mergeId(source, mode), sql.toBinds(main));

  // MERGE sin cambios (evento antiguo o duplicado): no se tocan las hijas.
  if (!res || !(res.rowsAffected > 0)) return { applied: false, stale: true };

  const childTables = sql.CHILD_TABLES_BY_SOURCE[source] || [];
  if (!childTables.length) return { applied: true, stale: false };
  const parent = PARENT_BIND[source](main);

  if (main.IS_DELETED === 'Y') {
    // REMOVE: tombstone de las hijas que lo admiten; las demás se conservan.
    for (const name of childTables) {
      if (sql.CHILD[name].soft) await run(conn, `TOMBSTONE_${name}`, Object.assign({ deleted_at: main.DELETED_AT }, parent));
    }
    return { applied: true, stale: false };
  }

  // INSERT/MODIFY: reemplazo completo de hijas (DELETE + INSERT) en la misma transacción.
  for (const name of childTables) {
    await run(conn, `DELETE_${name}`, parent);
    const rows = ((row.children && row.children[name]) || []).map((r) => sql.toBinds(r));
    await runMany(conn, `INSERT_${name}`, rows);
  }
  return { applied: true, stale: false };
}

function tally(stats, r) {
  if (r.applied) stats.applied++;
  else stats.skippedStale++;
}

/** Transacción única: COMMIT al final; ante cualquier error, ROLLBACK y se relanza. */
async function applyBatch(conn, rows, opts) {
  const stats = { applied: 0, skippedStale: 0 };
  try {
    for (const row of rows) tally(stats, await applyRow(conn, row, opts));
    await conn.commit();
  } catch (err) {
    await safeRollback(conn);
    throw err;
  }
  return stats;
}

/** Ruta lenta: una transacción por registro. */
async function applyOne(conn, row, opts) {
  try {
    const r = await applyRow(conn, row, opts);
    await conn.commit();
    return r;
  } catch (err) {
    await safeRollback(conn);
    throw err;
  }
}

async function safeRollback(conn) {
  try { await conn.rollback(); } catch (_) { /* se conserva el error original */ }
}

module.exports = { applyRow, applyBatch, applyOne };
