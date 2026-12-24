// Stand-in for Firebase Authentication: node mock-firebase.mjs <port> <temp dir>
// Accepts one account and signs ID tokens with a throwaway certificate, which the
// backend fetches from /certs instead of Google's.
import { execFileSync } from 'node:child_process'
import { createSign } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { join } from 'node:path'

const [port, dir] = process.argv.slice(2)
const keyFile = join(dir, 'firebase-key.pem'), certFile = join(dir, 'firebase-cert.pem')
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=contract',
  '-keyout', keyFile, '-out', certFile], { stdio: 'ignore' })
const key = readFileSync(keyFile), cert = readFileSync(certFile, 'utf8')

const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url')
function idToken() {
  const now = Math.floor(Date.now() / 1000)
  const data = `${b64({ alg: 'RS256', kid: 'contract', typ: 'JWT' })}.${b64({
    iss: 'https://securetoken.google.com/contract', aud: 'contract', sub: 'owner', iat: now, exp: now + 3600, auth_time: now })}`
  return `${data}.${createSign('RSA-SHA256').update(data).sign(key, 'base64url')}`
}

createServer(async (req, res) => {
  res.setHeader('access-control-allow-origin', '*')
  res.setHeader('access-control-allow-headers', '*')
  res.setHeader('content-type', 'application/json')
  if (req.method === 'OPTIONS') return res.end()
  if (req.url === '/certs') return res.end(JSON.stringify({ contract: cert }))
  let body = ''
  for await (const chunk of req) body += chunk
  const { email, password } = JSON.parse(body || '{}')
  if (req.url.startsWith('/v1/accounts:signInWithPassword') && email === 'me@example.com' && password === 'correct horse') {
    return res.end(JSON.stringify({ idToken: idToken() }))
  }
  res.statusCode = 400
  res.end(JSON.stringify({ error: { code: 400, message: 'INVALID_LOGIN_CREDENTIALS' } }))
}).listen(Number(port))
