'use strict';
// Replaces the __PREFIX__ placeholder in table definitions (Requirements 13.7, 13.8).
// Library: const { substitutePrefix } = require('./prefix');
// CLI (deploy.ps1): node install/lib/prefix.js <prefix> <inputFile> [outputFile]
//   Writes the substituted text to outputFile, or stdout when omitted.
//   Exits 1 with a message on stderr when the prefix is invalid.

const PLACEHOLDER = '__PREFIX__';

class PrefixError extends Error {
  constructor(message) {
    super(message);
    this.name = 'PrefixError';
  }
}

function substitutePrefix(text, prefix) {
  if (typeof prefix !== 'string' || prefix.trim() === '') {
    throw new PrefixError('Invalid prefix: the prefix must not be empty');
  }
  if (typeof text !== 'string') {
    throw new PrefixError('Invalid table definition: text expected');
  }
  const result = text.split(PLACEHOLDER).join(prefix);
  if (result.includes(PLACEHOLDER)) {
    throw new PrefixError(`Invalid prefix: ${PLACEHOLDER} remains after substitution`);
  }
  return result;
}

function main(argv) {
  const fs = require('fs');
  const [prefix, input, output] = argv;
  try {
    if (!input) throw new PrefixError('Usage: node prefix.js <prefix> <inputFile> [outputFile]');
    const result = substitutePrefix(fs.readFileSync(input, 'utf8'), prefix);
    if (output) fs.writeFileSync(output, result);
    else process.stdout.write(result);
    return 0;
  } catch (err) {
    process.stderr.write(`${err.message}\n`);
    return 1;
  }
}

if (require.main === module) {
  process.exitCode = main(process.argv.slice(2));
}

module.exports = { substitutePrefix, PrefixError, PLACEHOLDER };
