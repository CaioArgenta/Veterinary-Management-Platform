const { randomBytes } = require('node:crypto')
const supabase = require('./supabase')

const REDIRECT_CONVITE = new URL('/redefinir-senha', process.env.UNIVET_WEB_URL || 'https://univet-clinica.vercel.app').href

const MODULOS = [
  'dashboard',
  'tutores',
  'animais',
  'agenda',
  'consultas',
  'vacinacao',
  'funcionarios'
]

function erro(mensagem, status = 400) {
  const error = new Error(mensagem)
  error.status = status
  return error
}

function limparTelefone(valor) {
  return valor ? String(valor).replace(/\D/g, '') : ''
}

function validarDados(dados) {
  if (!dados || typeof dados !== 'object' || Array.isArray(dados)) {
    throw erro('Dados do funcionário inválidos.')
  }

  if (dados.senha !== undefined) {
    throw erro('O funcionário deve definir a própria senha por convite ou recuperação.')
  }
  const nome = typeof dados.nome_completo === 'string' ? dados.nome_completo.trim() : ''
  const email = typeof dados.email === 'string' ? dados.email.trim().toLowerCase() : ''
  const telefone = limparTelefone(dados.telefone)

  if (!nome || nome.length < 3) {
    throw erro('Informe o nome completo do funcionário.')
  }

  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw erro('Informe um e-mail válido.')
  }

  if (telefone && telefone.length < 10) {
    throw erro('Telefone inválido.')
  }

  if (
    dados.tipo !== undefined &&
    !['FUNCIONARIO', 'VETERINARIO'].includes(dados.tipo)
  ) {
    throw erro('Função inválida.')
  }

  return {
    nome_completo: nome,
    email,
    telefone: telefone || null,
    tipo: dados.tipo || 'FUNCIONARIO'
  }
}

function validarPermissoes(permissoes = []) {
  if (!Array.isArray(permissoes)) {
    throw erro('Formato de permissões inválido.')
  }

  const modulosRecebidos = new Set()

  return permissoes.map((permissao) => {
    if (!permissao || !MODULOS.includes(permissao.modulo)) {
      throw erro('Módulo de permissão inválido.')
    }

    if (modulosRecebidos.has(permissao.modulo)) {
      throw erro(
        `O módulo ${permissao.modulo} foi informado mais de uma vez.`
      )
    }

    modulosRecebidos.add(permissao.modulo)

    const podeVisualizar = permissao.pode_visualizar === true
    // O gerenciamento das contas e das permissões é exclusivo do administrador.
    const podeGerenciar = permissao.modulo !== 'funcionarios'
    const podeCadastrar = podeGerenciar && permissao.pode_cadastrar === true
    const podeEditar = podeGerenciar && permissao.pode_editar === true
    const podeExcluir = podeGerenciar && permissao.pode_excluir === true

    if (
      (podeCadastrar || podeEditar || podeExcluir) &&
      !podeVisualizar
    ) {
      throw erro(
        `O funcionário precisa poder visualizar o módulo ${permissao.modulo} para realizar outras ações.`
      )
    }

    return {
      modulo: permissao.modulo,
      pode_visualizar: podeVisualizar,
      pode_cadastrar: podeCadastrar,
      pode_editar: podeEditar,
      pode_excluir: podeExcluir
    }
  })
}

async function salvarPermissoes(
  perfilId,
  estabelecimentoId,
  permissoes = []
) {
  const recebidas = validarPermissoes(permissoes)

  const porModulo = new Map(
    recebidas.map((permissao) => [
      permissao.modulo,
      permissao
    ])
  )

  const registros = MODULOS.map((modulo) => {
    const permissao = porModulo.get(modulo)

    return {
      perfil_id: perfilId,
      estabelecimento_id: estabelecimentoId,
      modulo,
      pode_visualizar: permissao?.pode_visualizar || false,
      pode_cadastrar: permissao?.pode_cadastrar || false,
      pode_editar: permissao?.pode_editar || false,
      pode_excluir: permissao?.pode_excluir || false,
      atualizado_em: new Date().toISOString()
    }
  })

  const { error } = await supabase
    .from('permissoes_funcionarios')
    .upsert(registros, {
      onConflict: 'perfil_id,modulo'
    })

  if (error) throw error
}

async function listarFuncionarios(estabelecimentoId) {
  const { data, error } = await supabase
    .from('perfis')
    .select(`
      id,
      estabelecimento_id,
      nome_completo,
      email,
      telefone,
      tipo,
      crmv,
      ativo,
      criado_em,
      atualizado_em,
      permissoes_funcionarios:permissoes_funcionarios!fk_permissoes_perfil_clinica (
        modulo,
        pode_visualizar,
        pode_cadastrar,
        pode_editar,
        pode_excluir
      )
    `)
    .eq('estabelecimento_id', estabelecimentoId)
    .order('nome_completo')

  if (error) throw error

  return data || []
}

async function enviarConvite(email, usuarioId) {
  const { data, error } = await supabase.auth.admin.inviteUserByEmail(
    email,
    { redirectTo: REDIRECT_CONVITE }
  )

  if (error) {
    if (error.status === 429) {
      throw erro('Limite de envio de e-mails atingido. Tente novamente mais tarde.', 429)
    }

    throw erro(
      'Não foi possível enviar o convite. Confira a configuração de e-mail e o SMTP do Supabase.',
      502
    )
  }

  if (data?.user?.id !== usuarioId) {
    throw erro('Não foi possível confirmar a identidade do convite.', 502)
  }
}

// Só é chamada com o ID retornado por createUser, nunca com uma conta
// encontrada por e-mail. As FKs existentes removem perfil e permissões
// em cascata quando a conta de Auth é excluída.
async function compensarCadastro(usuarioId, estabelecimentoId) {
  try {
    const { error } = await supabase
      .from('perfis')
      .update({ ativo: false })
      .eq('id', usuarioId)
      .eq('estabelecimento_id', estabelecimentoId)
    if (error) console.error('Falha ao desativar perfil durante compensação:', usuarioId, error.code)
  } catch {
    console.error('Falha de comunicação ao desativar perfil:', usuarioId)
  }

  try {
    const { error } = await supabase.auth.admin.deleteUser(usuarioId)
    if (!error) return true
    console.error('Falha na compensação da conta de Auth:', usuarioId, error.code)
  } catch {
    console.error('Falha de comunicação na compensação da conta de Auth:', usuarioId)
  }

  // Não apagar outra conta nem afirmar que a compensação foi concluída.
  return false
}

async function criarFuncionario(dados, estabelecimentoId) {
  const funcionario = validarDados(dados)
  const permissoes = validarPermissoes(dados.permissoes || [])

  const { data: existente, error: erroBusca } = await supabase
    .from('perfis')
    .select('id')
    .eq('email', funcionario.email)
    .maybeSingle()

  if (erroBusca) throw erroBusca
  if (existente) throw erro('Já existe um perfil com este e-mail.', 409)

  // Criar exclusivamente uma conta nova. A senha aleatória não é
  // informada ao administrador nem gravada no perfil.
  const { data: conta, error: erroConta } =
    await supabase.auth.admin.createUser({
      email: funcionario.email,
      password: randomBytes(32).toString('base64url') + 'aA1!',
      email_confirm: false,
      user_metadata: { nome_completo: funcionario.nome_completo },
      app_metadata: { univet_convite_funcionario: true }
    })

  if (erroConta) {
    if (['email_exists', 'user_already_exists'].includes(erroConta.code) ||
        erroConta.status === 409) {
      throw erro('Este e-mail já está registrado na autenticação.', 409)
    }
    throw erro(erroConta.message || 'Não foi possível criar a conta.', 400)
  }

  const usuarioId = conta?.user?.id
  if (!usuarioId) throw erro('Não foi possível identificar a nova conta.', 502)

  try {
    // O perfil fica inativo enquanto as permissões são configuradas.
    const { error: erroPerfil } = await supabase
      .from('perfis')
      .insert({
        id: usuarioId,
        estabelecimento_id: estabelecimentoId,
        nome_completo: funcionario.nome_completo,
        email: funcionario.email,
        telefone: funcionario.telefone,
        tipo: funcionario.tipo,
        ativo: false
      })

    if (erroPerfil) throw erroPerfil

    await salvarPermissoes(usuarioId, estabelecimentoId, permissoes)

    // O envio utiliza a conta recém-criada e ainda não confirmada.
    // O funcionário só recebe o link depois da configuração de permissões.
    await enviarConvite(funcionario.email, usuarioId)

    const { data: perfil, error: erroAtivacao } = await supabase
      .from('perfis')
      .update({ ativo: true })
      .eq('id', usuarioId)
      .eq('estabelecimento_id', estabelecimentoId)
      .select()
      .single()

    if (erroAtivacao) throw erroAtivacao
    if (!perfil) throw erro('Não foi possível ativar o perfil.', 500)

    return perfil
  } catch (error) {
    if (!await compensarCadastro(usuarioId, estabelecimentoId)) {
      throw erro(
        'O cadastro falhou e a remoção automática não foi confirmada. Verifique a conta no Supabase antes de tentar novamente.',
        503
      )
    }
    throw error
  }
}

async function reenviarConvite(id, estabelecimentoId) {
  const { data: perfil, error: erroPerfil } = await supabase
    .from('perfis')
    .select('id, email, tipo, ativo')
    .eq('id', id)
    .eq('estabelecimento_id', estabelecimentoId)
    .maybeSingle()

  if (erroPerfil) throw erroPerfil
  if (!perfil) return null
  if (!perfil.ativo || perfil.tipo === 'ADMINISTRADOR') {
    throw erro('Não é possível reenviar o convite para este perfil.', 403)
  }

  const { data, error } = await supabase.auth.admin.getUserById(id)
  if (error) throw erro('Não foi possível localizar a conta na autenticação.', 502)

  const usuario = data?.user
  if (!usuario || usuario.id !== id ||
      usuario.email?.toLowerCase() !== perfil.email?.toLowerCase() ||
      usuario.app_metadata?.univet_convite_funcionario !== true) {
    throw erro('Esta conta não corresponde a um convite do UniVet.', 409)
  }

  if (usuario.email_confirmed_at) {
    throw erro('O e-mail já foi confirmado. Oriente o funcionário a usar a recuperação de senha.', 409)
  }

  await enviarConvite(perfil.email, perfil.id)
  return { mensagem: 'Convite enviado novamente.' }
}

async function atualizarFuncionario(
  id,
  dados,
  estabelecimentoId
) {
  const { data: atual, error: erroAtual } = await supabase
    .from('perfis')
    .select('id, tipo')
    .eq('id', id)
    .eq('estabelecimento_id', estabelecimentoId)
    .maybeSingle()

  if (erroAtual) throw erroAtual
  if (!atual) return null

  if (atual.tipo === 'ADMINISTRADOR') {
    throw erro(
      'Não é possível editar um administrador por esta tela.',
      403
    )
  }

  const funcionario = validarDados(dados)

  const permissoes = dados.permissoes === undefined
    ? undefined
    : validarPermissoes(dados.permissoes)

  const { data: duplicado, error: erroDuplicado } = await supabase
    .from('perfis')
    .select('id')
    .eq('email', funcionario.email)
    .neq('id', id)
    .maybeSingle()

  if (erroDuplicado) throw erroDuplicado

  if (duplicado) {
    throw erro('Este e-mail já está sendo utilizado.', 409)
  }

  const atualizacaoAuth = {
    email: funcionario.email,
    user_metadata: {
      nome_completo: funcionario.nome_completo
    }
  }

  const { error: erroAuth } =
    await supabase.auth.admin.updateUserById(id, atualizacaoAuth)

  if (erroAuth) {
    throw erro(
      erroAuth.message || 'Não foi possível atualizar a conta.'
    )
  }

  const { data, error } = await supabase
    .from('perfis')
    .update({
      nome_completo: funcionario.nome_completo,
      email: funcionario.email,
      telefone: funcionario.telefone,
      tipo: funcionario.tipo,
      atualizado_em: new Date().toISOString()
    })
    .eq('id', id)
    .eq('estabelecimento_id', estabelecimentoId)
    .select()
    .single()

  if (error) throw error

  if (permissoes !== undefined) {
    await salvarPermissoes(id, estabelecimentoId, permissoes)
  }

  return data
}

async function alterarStatusFuncionario(
  id,
  ativo,
  estabelecimentoId
) {
  if (typeof ativo !== 'boolean') {
    throw erro(
      'Informe se o funcionário deve ficar ativo ou inativo.'
    )
  }

  const { data: atual, error: erroAtual } = await supabase
    .from('perfis')
    .select('id, tipo')
    .eq('id', id)
    .eq('estabelecimento_id', estabelecimentoId)
    .maybeSingle()

  if (erroAtual) throw erroAtual
  if (!atual) return null

  if (atual.tipo === 'ADMINISTRADOR') {
    throw erro(
      'Não é possível desativar um administrador por esta tela.',
      403
    )
  }

  const { data, error } = await supabase
    .from('perfis')
    .update({
      ativo,
      atualizado_em: new Date().toISOString()
    })
    .eq('id', id)
    .eq('estabelecimento_id', estabelecimentoId)
    .select('id, nome_completo, email, ativo')
    .single()

  if (error) throw error

  return data
}

module.exports = {
  MODULOS,
  listarFuncionarios,
  criarFuncionario,
  reenviarConvite,
  atualizarFuncionario,
  alterarStatusFuncionario
}