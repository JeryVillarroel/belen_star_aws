'use strict';
// Stores a chat message (Spanish) and its English translation with the same
// sequential nine-digit file name. Existing files are never modified.
//
// Usage: node aux_files/tools/next-chat-file.js <spanish.txt> <english.txt> [requestedName]
//   The two arguments are paths of files holding the message texts (UTF-8).

const fs = require('node:fs');
const path = require('node:path');

const NAME_RE = /^(\d{9})\.txt$/;

function formatName(n) {
  return String(n).padStart(9, '0') + '.txt';
}

// Smallest unused nine-digit number above the highest existing one.
function nextChatFileName(existingNames) {
  let max = 0;
  for (const name of existingNames || []) {
    const m = NAME_RE.exec(name);
    if (m) max = Math.max(max, parseInt(m[1], 10));
  }
  return formatName(max + 1);
}

// Writes both files. Returns { name, conflict, requestedName }.
// If requestedName already exists in the Spanish dir, it is left unchanged,
// the next unused number is used and conflict is true.
function storeChatMessage(rootDir, spanishText, englishText, requestedName) {
  const esDir = path.join(rootDir, 'design', 'chat_messages', 'spanish');
  const enDir = path.join(rootDir, 'design', 'chat_messages', 'english');
  fs.mkdirSync(esDir, { recursive: true });
  fs.mkdirSync(enDir, { recursive: true });
  const existing = fs.readdirSync(esDir);
  const next = nextChatFileName(existing);
  let name = next;
  let conflict = false;
  if (requestedName) {
    if (existing.includes(requestedName)) conflict = true;
    else name = requestedName;
  }
  // 'wx' fails instead of overwriting an existing file.
  fs.writeFileSync(path.join(esDir, name), spanishText, { encoding: 'utf8', flag: 'wx' });
  fs.writeFileSync(path.join(enDir, name), englishText, { encoding: 'utf8', flag: 'wx' });
  return { name, conflict, requestedName: requestedName || null };
}

if (require.main === module) {
  const [esFile, enFile, requested] = process.argv.slice(2);
  if (!esFile || !enFile) {
    console.error('Usage: node next-chat-file.js <spanish.txt> <english.txt> [requestedName]');
    process.exit(1);
  }
  const root = path.resolve(__dirname, '..', '..');
  const res = storeChatMessage(root, fs.readFileSync(esFile, 'utf8'), fs.readFileSync(enFile, 'utf8'), requested);
  if (res.conflict) {
    console.warn(`Conflict: ${res.requestedName} already exists and was left unchanged.`);
  }
  console.log(`Stored ${res.name}`);
}

module.exports = { nextChatFileName, storeChatMessage, formatName };
