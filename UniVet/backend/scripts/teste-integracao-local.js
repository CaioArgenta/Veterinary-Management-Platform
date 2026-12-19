const assert = require('node:assert/strict')
const { randomUUID } = require('node:crypto')
const { service, publicClient, emails, password, check } = require('./local-demo')

async function login(email) {
  const client = publicClient()
  const { user } = check(await client.auth.signInWithPassword({ email, password }), 'Login ' + email)
  const profile = check(await client.from('perfis').select('id,estabelecimento_id').eq('id', user.id).single(), 'Perfil')
  return { client, profile }
}
const success = label => console.log('OK - ' + label)
async function main() {
  const a = await login(emails.a)
  const b = await login(emails.b)
  const staff = await login(emails.funcionario)
  const clinic = a.profile.estabelecimento_id
  const other = b.profile.estabelecimento_id
  assert.notEqual(clinic, other)
  const ownAnimals = check(await a.client.from('animais').select('id').eq('estabelecimento_id', clinic), 'Animais A')
  assert.ok(ownAnimals.length)
  const animal = ownAnimals[0].id
  const foreignAnimals = check(await b.client.from('animais').select('id').eq('estabelecimento_id', other), 'Animais B')
  assert.ok(foreignAnimals.length)
  assert.equal(check(await a.client.from('animais').select('id').eq('estabelecimento_id', other), 'Isolamento A').length, 0)
  assert.equal(check(await b.client.from('animais').select('id').eq('estabelecimento_id', clinic), 'Isolamento B').length, 0)
  assert.ok(check(await staff.client.from('animais').select('id').eq('estabelecimento_id', clinic), 'Leitura funcionário').length)
  success('Isolamento entre clínicas e leitura do funcionário')

  const ids = [randomUUID(), randomUUID()]
  const future = new Date(Date.now() + (365 + Math.floor(Math.random() * 1000)) * 86400000).toISOString().slice(0, 10)
  const values = { estabelecimento_id: clinic, animal_id: animal, veterinario_id: a.profile.id, data: future, horario_inicio: '09:00:00', horario_fim: '09:30:00', status: 'AGENDADO' }
  try {
    let result = await staff.client.from('agendamentos').insert({ ...values, id: ids[0] })
    assert.equal(result.error?.code, '42501', 'Funcionário deve ter INSERT bloqueado')
    const seeded = check(await a.client.from('agendamentos').select('id').eq('estabelecimento_id', clinic).limit(1).single(), 'Agendamento inicial')
    result = await staff.client.from('agendamentos').update({ motivo: 'TESTE NÃO AUTORIZADO' }).eq('id', seeded.id).select('id')
    assert.ok(result.error?.code === '42501' || (!result.error && result.data.length === 0))
    result = await staff.client.from('agendamentos').delete().eq('id', seeded.id).select('id')
    assert.ok(result.error?.code === '42501' || (!result.error && result.data.length === 0))
    success('Cadastro, edição e exclusão bloqueados para funcionário de leitura')

    result = await a.client.from('agendamentos').insert({ ...values, id: ids[0], animal_id: foreignAnimals[0].id })
    assert.equal(result.error?.code, '23503', 'FK composta deve bloquear animal da outra clínica')
    success('Chave estrangeira impede vínculo entre clínicas')

    const results = await Promise.all(ids.map(id => a.client.from('agendamentos').insert({ ...values, id }).select('id').single()))
    const accepted = results.filter(r => !r.error)
    const rejected = results.filter(r => r.error)
    assert.equal(accepted.length, 1)
    assert.equal(rejected.length, 1)
    assert.equal(rejected[0].error.code, '23P01')
    success('Duas requisições concorrentes: uma aceita, outra bloqueada (23P01)')

    const recordId = accepted[0].data.id
    check(await a.client.from('agendamentos').update({ motivo: 'Auditoria local' }).eq('id', recordId).select('id').single(), 'Atualização administrador')
    const logs = check(await service.from('audit_logs').select('*').eq('registro_id', recordId).eq('tabela', 'agendamentos'), 'Auditoria')
    assert.ok(logs.some(l => l.acao === 'INSERT' && l.usuario_id === a.profile.id && l.estabelecimento_id === clinic && l.criado_em && l.dados_novos))
    assert.ok(logs.some(l => l.acao === 'UPDATE' && l.usuario_id === a.profile.id && l.estabelecimento_id === clinic && l.criado_em && l.dados_anteriores && l.dados_novos))
    success('Auditoria de INSERT e UPDATE com autoria, clínica, data e estados')
  } finally {
    check(await service.from('agendamentos').delete().in('id', ids), 'Limpeza dos agendamentos de teste locais')
  }
  console.log('Todos os cenários de integração acima foram aprovados.')
}
main().catch(error => { console.error(error); process.exitCode = 1 })
