#!/usr/bin/env node
// Stands in for Claude: does the scripted work named in EVAL_WORK, inside the repository.
import { work } from './work.mjs';
const [name, variant] = process.env.EVAL_WORK.split('/');
const say = event => console.log(JSON.stringify(event));
let id = 0;
const tool = (toolName, input, output = '') => {
  id++;
  say({ type: 'assistant', message: { content: [{ type: 'tool_use', id: `t${id}`, name: toolName, input }] } });
  say({ type: 'user', message: { content: [{ type: 'tool_result', tool_use_id: `t${id}`, content: output }] } });
};
work[name][variant].run(tool, process.env.OUT);
say({ type: 'result', is_error: false, total_cost_usd: 0.1, duration_ms: 60000 });
