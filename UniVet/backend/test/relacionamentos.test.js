// Testes locais sem credenciais ou conexão com o Supabase.
// Validam as consultas geradas e a tradução de erro de conflito da API;
// não substituem os testes de integração com PostgREST/PostgreSQL.
const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')

const consultas = []
const cliente = {
  from(tabela) {
    const encadeamento = new Proxy({}, {
      get(_, prop) {
        if (prop === 'then') {
          return (resolve, reject) => Promise.resolve({
            data: null, error: null, count: 0
          }).then(resolve, reject)
        }
        if (prop === 'select') {
          return (campos) => {
            if (typeof campos === 'string') consultas.push({ tabela, campos })
            return encadeamento
          }
        }
        return () => encadeamento
      }
    })
    return encadeamento
  }
}

// Injeção de um cliente simulado nos serviços que importam o cliente
// administrativo no nível do módulo. Nenhuma chave real é carregada.
const clientePath = require.resolve('../src/services/supabase')
require.cache[clientePath] = { id: clientePath, filename: clientePath, loaded: true, exports: cliente }

const agenda = require('../src/services/agendaService')
const animais = require('../src/services/animaisService')
const tutores = require('../src/services/tutoresService')
const prontuario = require('../src/services/consultasService')
const vacinas = require('../src/services/vacinacaoService')
const dashboard = require('../src/services/dashboardService')
const funcionarios = require('../src/services/funcionariosService')

const id = 'id-teste'
const clinica = 'clinica-teste'
const relacionamentos = {
  agenda: ['animais:animais!fk_agendamentos_animal_clinica', 'animal_tutores:animal_tutores!fk_animal_tutores_animal_clinica', 'tutores:tutores!fk_animal_tutores_tutor_clinica'],
  animais: ['animal_tutores:animal_tutores!fk_animal_tutores_animal_clinica', 'tutores:tutores!fk_animal_tutores_tutor_clinica'],
  tutores: ['animal_tutores:animal_tutores!fk_animal_tutores_tutor_clinica', 'animais:animais!fk_animal_tutores_animal_clinica'],
  prontuario: ['animais:animais!fk_consultas_animal_clinica'],
  vacinas: ['animais:animais!fk_vacinacoes_animal_clinica'],
  funcionarios: ['permissoes_funcionarios:permissoes_funcionarios!fk_permissoes_perfil_clinica']
}

const casos = [
  ['Agenda: listar', () => agenda.listar(clinica, {}, cliente), relacionamentos.agenda],
  ['Agenda: buscar', () => agenda.buscarPorId(id, clinica, cliente), relacionamentos.agenda],
  ['Animais: listar', () => animais.listarAnimais(clinica, cliente), relacionamentos.animais],
  ['Animais: buscar', () => animais.buscarAnimal(id, clinica, cliente), relacionamentos.animais],
  ['Tutores: listar', () => tutores.listarTutores(cliente, clinica), relacionamentos.tutores],
  ['Tutores: buscar', () => tutores.buscarTutor(cliente, id, clinica), relacionamentos.tutores],
  ['Consultas: listar', () => prontuario.listarConsultas(clinica, cliente), relacionamentos.prontuario],
  ['Consultas: buscar', () => prontuario.buscarConsulta(id, clinica, cliente), relacionamentos.prontuario],
  ['Vacinação: listar', () => vacinas.listar(clinica, cliente), relacionamentos.vacinas],
  ['Vacinação: buscar', () => vacinas.buscarPorId(id, clinica, cliente), relacionamentos.vacinas],
  ['Funcionários: listar', () => funcionarios.listarFuncionarios(clinica), relacionamentos.funcionarios]
]
for (const [nome, executar, esperados] of casos) {
  test(nome, async () => {
    consultas.length = 0
    await executar()
    assert.equal(consultas.length, 1)
    for (const relacionamento of esperados) {
      assert.ok(consultas[0].campos.includes(relacionamento), relacionamento)
    }
  })
}

test('Dashboard backend: quatro relacionamentos de agenda', async () => {
  consultas.length = 0
  await dashboard.buscarDashboard(clinica)
  const joins = consultas.filter(c => c.tabela === 'agendamentos')
  assert.equal(joins.length, 4)
  for (const { campos } of joins) {
    assert.ok(campos.includes('animais:animais!fk_agendamentos_animal_clinica'))
  }
})

test('Dashboard frontend: dois joins de agenda e um de vacinação', () => {
  const fonte = fs.readFileSync(path.resolve(__dirname, '../../frontend/src/pages/Dashboard.jsx'), 'utf8')
  assert.equal((fonte.match(/animais:animais!fk_agendamentos_animal_clinica/g) || []).length, 2)
  assert.equal((fonte.match(/animais:animais!fk_vacinacoes_animal_clinica/g) || []).length, 1)
  assert.doesNotMatch(fonte, /\banimais\s*\(/)
})

const controller = require('../src/controllers/agendaController')
for (const [acao, metodo] of [['criar', 'criar'], ['atualizar', 'atualizar']]) {
  test(`Agenda: ${acao} converte 23P01 em HTTP 409`, async () => {
    const original = agenda[metodo]
    agenda[metodo] = async () => { throw Object.assign(new Error('Conflito simulado'), { code: '23P01' }) }
    const resposta = {
      status(codigo) { this.codigo = codigo; return this },
      json(corpo) { this.corpo = corpo; return this }
    }
    try {
      await controller[acao]({ body: {}, params: { id }, estabelecimentoId: clinica, supabase: cliente }, resposta)
      assert.equal(resposta.codigo, 409)
      assert.match(resposta.corpo.mensagem, /já possui um agendamento/)
      assert.equal(resposta.corpo.detalhe, undefined)
    } finally {
      agenda[metodo] = original
    }
  })
}
