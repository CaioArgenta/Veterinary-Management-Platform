const { service, password, emails, check } = require('./local-demo')
const today = new Date().toISOString().slice(0, 10)
const add = async (table, values) => check(await service.from(table).insert(values).select().single(), table)

async function account(clinic, email, name, type) {
  const result = check(await service.auth.admin.createUser({ email, password, email_confirm: true }), 'auth.users')
  const id = result.user.id
  return add('perfis', { id, estabelecimento_id: clinic.id, nome_completo: name, email, tipo: type, ativo: true })
}

async function main() {
  const clinics = check(await service.from('estabelecimentos').select('id').limit(1), 'verificar base vazia')
  if (clinics.length) throw new Error('Base local não está vazia. Não foram inseridos dados. Se quiser recriar, faça reset somente local.')
  for (const [key, suffix] of [['a', 'A'], ['b', 'B']]) {
    const clinic = await add('estabelecimentos', { nome: 'Clínica demonstração ' + suffix, tipo: 'CLINICA', cidade: 'Ourinhos', estado: 'SP' })
    const admin = await account(clinic, emails[key], 'Admin demonstração ' + suffix, 'ADMINISTRADOR')
    const tutor = await add('tutores', { estabelecimento_id: clinic.id, nome_completo: 'Tutor fictício ' + suffix })
    const animal = await add('animais', { estabelecimento_id: clinic.id, nome: 'Paciente fictício ' + suffix, especie: 'CANINO', sexo: 'INDEFINIDO' })
    await add('animal_tutores', { estabelecimento_id: clinic.id, animal_id: animal.id, tutor_id: tutor.id, principal: true })
    const appointment = await add('agendamentos', { estabelecimento_id: clinic.id, animal_id: animal.id, veterinario_id: admin.id, data: today, horario_inicio: '09:00:00', horario_fim: '09:30:00', status: 'CONCLUIDO' })
    await add('consultas', { estabelecimento_id: clinic.id, animal_id: animal.id, veterinario_id: admin.id, agendamento_id: appointment.id, queixa: 'Registro fictício para demonstração' })
    await add('vacinacoes', { estabelecimento_id: clinic.id, animal_id: animal.id, veterinario_id: admin.id, nome_vacina: 'Vacina de demonstração', data_aplicacao: today })
    if (key === 'a') {
      const staff = await account(clinic, emails.funcionario, 'Funcionário somente leitura', 'FUNCIONARIO')
      check(await service.from('permissoes_funcionarios').insert(['dashboard','tutores','animais','agenda','consultas','vacinacao','funcionarios'].map(modulo => ({
        perfil_id: staff.id, estabelecimento_id: clinic.id, modulo, pode_visualizar: true, pode_cadastrar: false, pode_editar: false, pode_excluir: false,
      }))), 'permissões')
    }
  }
  console.log('Dados fictícios criados com sucesso. Contas locais:')
  console.table(emails)
  console.log('Senha local das três contas: ' + password)
}
main().catch(error => { console.error(error.message); console.error('Se houve inserção parcial, recrie somente a base local antes de tentar novamente.'); process.exitCode = 1 })
