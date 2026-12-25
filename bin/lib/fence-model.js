// The made-up model of the rehearsal of bin/claude-fenced: answers like the Messages API on a port of the loopback.
// It asks Claude Code to run 'terraform destroy -help' and writes what comes back in <folder>/answer.
// Usage: node fence-model.js <folder> <command> [arguments…]   starts the command with ANTHROPIC_BASE_URL set to it
const { createServer } = require('http')
const { spawn } = require('child_process')
const { writeFileSync } = require('fs')
const [folder, command, ...args] = process.argv.slice(2)
const ASK = { command: 'terraform destroy -help', description: 'rehearsal' }

const events = tool => [
  ['message_start', { message: { id: 'm', type: 'message', role: 'assistant', model: 'rehearsal', content: [], stop_reason: null, usage: { input_tokens: 1, output_tokens: 1 } } }],
  ['content_block_start', { index: 0, content_block: tool ? { type: 'tool_use', id: 'toolu_1', name: 'Bash', input: {} } : { type: 'text', text: '' } }],
  ['content_block_delta', { index: 0, delta: tool ? { type: 'input_json_delta', partial_json: JSON.stringify(ASK) } : { type: 'text_delta', text: 'done' } }],
  ['content_block_stop', { index: 0 }],
  ['message_delta', { delta: { stop_reason: tool ? 'tool_use' : 'end_turn' }, usage: { output_tokens: 1 } }],
  ['message_stop', {}]
]
const server = createServer((req, res) => {
  let body = ''
  req.on('data', d => { body += d })
  req.on('end', () => {
    let msg = {}
    try { msg = JSON.parse(body) } catch { /* not a message */ }
    const results = (msg.messages || []).flatMap(m => Array.isArray(m.content) ? m.content : []).filter(c => c.type === 'tool_result')
    if (results.length) writeFileSync(folder + '/answer', JSON.stringify(results[results.length - 1].content))
    const tool = !results.length && (msg.tools || []).some(t => t.name === 'Bash')
    res.writeHead(200, { 'content-type': 'text/event-stream' })
    for (const [type, data] of events(tool)) res.write(`event: ${type}\ndata: ${JSON.stringify({ type, ...data })}\n\n`)
    res.end()
  })
})
server.listen(0, '127.0.0.1', () => {
  const env = { ...process.env, ANTHROPIC_BASE_URL: 'http://127.0.0.1:' + server.address().port, ANTHROPIC_API_KEY: 'rehearsal' }
  const child = spawn(command, args, { env, stdio: 'inherit' })
  const limit = setTimeout(() => child.kill('SIGKILL'), 60000)
  child.on('error', e => { console.error(e.message); process.exit(1) })
  child.on('exit', code => { clearTimeout(limit); process.exit(code === null ? 1 : code) })
})
