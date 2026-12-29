// What must never cost anybody their work: node test/hard.test.js <Kadr.exe or -> [folder for pictures] [parts, for example kill,full]
// These take their time and do not belong to the ordinary run.
import fs from 'node:fs/promises';
import path from 'node:path';
import { hard } from './hard.js';

const [program = '-', folder, parts] = process.argv.slice(2), shots = path.resolve(folder ?? 'build/shots');
await fs.mkdir(shots, { recursive: true });
process.exit(await hard(program === '-' ? null : program, shots, parts?.split(',')) ? 0 : 1);
