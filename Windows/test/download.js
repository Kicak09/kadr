// A process that fetches a model like Kadr does and is ended from outside: node download.js <folder> <model as JSON>
import { Speech } from '../main/speech.js';
const [folder, model] = process.argv.slice(2), speech = new Speech({ folder, fetch: (address, options) => fetch(address, options), fork: () => { throw new Error('not here'); }, model: JSON.parse(model) });
await speech.download();
for (;;) { const state = await speech.state(); console.log(JSON.stringify(state)); if (!state.step) break; await new Promise((done) => setTimeout(done, 20)); }
