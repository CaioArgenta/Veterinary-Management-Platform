const path = require('node:path')
require('dotenv').config({ path: path.resolve(__dirname, '../.env'), quiet: true })
const { createClient } = require('@supabase/supabase-js')
const url = process.env.SUPABASE_URL
if (!['http://127.0.0.1:54321', 'http://localhost:54321'].includes(url)) {
  throw new Error('Este script só pode usar o Supabase local na porta 54321.')
}
if (!process.env.SUPABASE_SECRET_KEY || !process.env.SUPABASE_ANON_KEY) {
  throw new Error('Preencha as chaves locais no backend/.env.')
}
const options = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } }
const service = createClient(url, process.env.SUPABASE_SECRET_KEY, options)
const publicClient = () => createClient(url, process.env.SUPABASE_ANON_KEY, options)
const password = 'UniVetLocal!2026'
const emails = {
  a: 'admin.a@example.com',
  b: 'admin.b@example.com',
  funcionario: 'funcionario.a@example.com',
}
function check(result, context) {
  if (result.error) throw new Error(context + ': ' + result.error.message)
  return result.data
}
module.exports = { service, publicClient, password, emails, check }
