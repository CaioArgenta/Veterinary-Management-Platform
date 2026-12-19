// Testes locais do fluxo de convite. Nenhuma conta real é criada.
const test = require('node:test')
const assert = require('node:assert/strict')
const path = require('node:path')
const fs = require('node:fs')

const id = 'perfil-novo'
const clinica = 'clinica-teste'
const email = 'funcionario@example.invalid'
const base = {
  nome_completo: 'Funcionário Teste',
  email,
  telefone: '',
  tipo: 'FUNCIONARIO',
  permissoes: [{ modulo: 'agenda', pode_visualizar: true }]
}

let chamadas
let falhas
let respostaPerfil
let respostaUsuario
let atributosConta

function reiniciar(config = {}) {
  chamadas = []
  falhas = config
  respostaPerfil = config.perfil || null
  respostaUsuario = config.usuario || {
    id, email, app_metadata: { univet_convite_funcionario: true }
  }
  atributosConta = null
}
reiniciar()

function resultado(etapa, data = null) {
  chamadas.push(etapa)
  return {
    data: falhas[etapa] ? null : data,
    error: falhas[etapa] || null
  }
}

const cliente = {
  auth: {
    admin: {
      async createUser(atributos) {
        atributosConta = atributos
        return resultado('criar-conta', { user: { id } })
      },
      async inviteUserByEmail(endereco, opcoes) {
        assert.equal(endereco, email)
        assert.equal(opcoes.redirectTo, 'https://univet-clinica.vercel.app/redefinir-senha')
        return resultado('enviar-convite', { user: { id } })
      },
      async deleteUser(usuarioId) {
        assert.equal(usuarioId, id)
        return resultado('excluir-conta')
      },
      async getUserById(usuarioId) {
        assert.equal(usuarioId, id)
        return resultado('buscar-conta', { user: respostaUsuario })
      }
    }
  },
  from(tabela) {
    let etapa
    let data
    const b = {
      select() { etapa ||= 'buscar-perfil'; return b },
      eq(campo, valor) {
        if (campo === 'estabelecimento_id') assert.equal(valor, clinica)
        return b
      },
      insert(perfil) {
        assert.equal(tabela, 'perfis')
        assert.equal(perfil.id, id)
        assert.equal(perfil.estabelecimento_id, clinica)
        assert.equal(perfil.ativo, false)
        etapa = 'criar-perfil'
        return b
      },
      upsert(permissoes, opcoes) {
        assert.equal(tabela, 'permissoes_funcionarios')
        assert.equal(opcoes.onConflict, 'perfil_id,modulo')
        assert.equal(permissoes.length, 7)
        assert.ok(permissoes.every(p => p.perfil_id === id && p.estabelecimento_id === clinica))
        etapa = 'salvar-permissoes'
        return b
      },
      update(atualizacao) {
        etapa = atualizacao.ativo ? 'ativar-perfil' : 'desativar-perfil'
        data = { id, email, ativo: atualizacao.ativo }
        return b
      },
      maybeSingle() { return Promise.resolve(resultado(etapa, respostaPerfil)) },
      single() { return Promise.resolve(resultado(etapa, data)) },
      then(resolve, reject) { return Promise.resolve(resultado(etapa, data)).then(resolve, reject) }
    }
    return b
  }
}

const clientePath = require.resolve('../src/services/supabase')
require.cache[clientePath] = { id: clientePath, filename: clientePath, loaded: true, exports: cliente }
const service = require('../src/services/funcionariosService')

test('convite: cria conta nova, prepara perfil e permissões, envia convite e ativa', async () => {
  reiniciar()
  const perfil = await service.criarFuncionario(base, clinica)
  assert.equal(perfil.ativo, true)
  assert.deepEqual(chamadas, ['buscar-perfil', 'criar-conta', 'criar-perfil', 'salvar-permissoes', 'enviar-convite', 'ativar-perfil'])
  assert.equal(atributosConta.email_confirm, false)
  assert.ok(atributosConta.password.length >= 32)
  assert.equal(atributosConta.app_metadata.univet_convite_funcionario, true)
  assert.ok(!Object.hasOwn(perfil, 'password'))
})

test('convite: rejeita senha fornecida pelo administrador', async () => {
  reiniciar()
  await assert.rejects(service.criarFuncionario({ ...base, senha: 'SenhaTeste!' }, clinica), { status: 400 })
  assert.deepEqual(chamadas, [])
})

test('convite: não cria nem remove conta quando perfil já existe', async () => {
  reiniciar({ perfil: { id: 'existente' } })
  await assert.rejects(service.criarFuncionario(base, clinica), { status: 409 })
  assert.deepEqual(chamadas, ['buscar-perfil'])
})

test('convite: não remove conta de autenticação preexistente', async () => {
  reiniciar({ 'criar-conta': { code: 'email_exists', status: 422 } })
  await assert.rejects(service.criarFuncionario(base, clinica), { status: 409 })
  assert.deepEqual(chamadas, ['buscar-perfil', 'criar-conta'])
})

for (const etapa of ['criar-perfil', 'salvar-permissoes', 'enviar-convite', 'ativar-perfil']) {
  test(`convite: compensa falha em ${etapa}`, async () => {
    reiniciar({ [etapa]: { code: 'falha_simulada', status: 500 } })
    await assert.rejects(service.criarFuncionario(base, clinica))
    assert.deepEqual(chamadas.slice(-2), ['desativar-perfil', 'excluir-conta'])
    assert.equal(chamadas.includes('ativar-perfil'), etapa === 'ativar-perfil')
  })
}

test('convite: sinaliza compensação não confirmada, sem afirmar sucesso', async () => {
  reiniciar({ 'salvar-permissoes': { code: 'falha' }, 'excluir-conta': { code: 'falha' } })
  await assert.rejects(service.criarFuncionario(base, clinica), { status: 503 })
  assert.deepEqual(chamadas.slice(-2), ['desativar-perfil', 'excluir-conta'])
})

const perfilExistente = { id, email, ativo: true, tipo: 'FUNCIONARIO' }

test('reenvio: usa o perfil da clínica e a conta ainda não confirmada', async () => {
  reiniciar({ perfil: perfilExistente })
  const resultado = await service.reenviarConvite(id, clinica)
  assert.match(resultado.mensagem, /novamente/)
  assert.deepEqual(chamadas, ['buscar-perfil', 'buscar-conta', 'enviar-convite'])
})

test('reenvio: não encontra perfil de outra clínica', async () => {
  reiniciar()
  assert.equal(await service.reenviarConvite(id, clinica), null)
  assert.deepEqual(chamadas, ['buscar-perfil'])
})

test('reenvio: rejeita conta já confirmada sem enviar e-mail', async () => {
  reiniciar({ perfil: perfilExistente, usuario: { id, email, email_confirmed_at: '2026-12-19', app_metadata: { univet_convite_funcionario: true } } })
  await assert.rejects(service.reenviarConvite(id, clinica), { status: 409 })
  assert.deepEqual(chamadas, ['buscar-perfil', 'buscar-conta'])
})

test('reenvio: rejeita perfil desativado', async () => {
  reiniciar({ perfil: { ...perfilExistente, ativo: false } })
  await assert.rejects(service.reenviarConvite(id, clinica), { status: 403 })
  assert.deepEqual(chamadas, ['buscar-perfil'])
})

test('reenvio: não altera conta sem marcador administrativo de convite', async () => {
  reiniciar({ perfil: perfilExistente, usuario: { id, email, app_metadata: {} } })
  await assert.rejects(service.reenviarConvite(id, clinica), { status: 409 })
  assert.deepEqual(chamadas, ['buscar-perfil', 'buscar-conta'])
})

test('middleware administrativo: nega funcionário mesmo com permissão de edição', () => {
  const guard = require('../src/middlewares/apenasAdministrador')
  const res = { status(codigo) { this.codigo = codigo; return this }, json() {} }
  guard({ perfil: { tipo: 'FUNCIONARIO' } }, res, () => assert.fail('não pode passar'))
  assert.equal(res.codigo, 403)
  let passou = false
  guard({ perfil: { tipo: 'ADMINISTRADOR' } }, {}, () => { passou = true })
  assert.equal(passou, true)
})

test('rotas de mutação e auditoria incluem o middleware administrativo', () => {
  const fonte = fs.readFileSync(path.resolve(__dirname, '../src/routes/funcionariosRoutes.js'), 'utf8')
  assert.equal((fonte.match(/\n  apenasAdministrador,/g) || []).length, 4)
  const auditoria = fs.readFileSync(path.resolve(__dirname, '../src/routes/rastreabilidadeRoutes.js'), 'utf8')
  assert.match(auditoria, /router\.get\('\/', auth, apenasAdministrador,/)
})
