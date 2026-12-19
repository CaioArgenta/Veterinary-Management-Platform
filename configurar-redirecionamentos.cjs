/* Execute uma vez na raiz do repositório, antes de fazer commit.
   Muda somente os dois redirecionamentos fixos. Não substitui serviços completos. */
const fs = require('node:fs')
const path = require('node:path')
const changes = [
  ['UniVet/backend/src/services/funcionariosService.js',
    "const REDIRECT_CONVITE = 'https://univet-clinica.vercel.app/redefinir-senha'",
    "const REDIRECT_CONVITE = new URL('/redefinir-senha', process.env.UNIVET_WEB_URL || 'https://univet-clinica.vercel.app').href"],
  ['UniVet/frontend/src/services/auth.js',
    "redirectTo: 'https://univet-clinica.vercel.app/redefinir-senha',",
    "redirectTo: new URL('/redefinir-senha', window.location.origin).href,"],
]
const pending = []
for (const [relative, before, after] of changes) {
  const file = path.join(__dirname, relative)
  const source = fs.readFileSync(file, 'utf8')
  if (source.includes(after)) { console.log('Já atualizado: ' + relative); continue }
  if (source.split(before).length !== 2) throw new Error('Trecho esperado não encontrado de forma inequívoca em ' + relative + '. Nenhuma alteração foi gravada.')
  pending.push([file, source.replace(before, after), relative])
}
for (const [file, contents, relative] of pending) {
  fs.writeFileSync(file, contents)
  console.log('Atualizado: ' + relative)
}
