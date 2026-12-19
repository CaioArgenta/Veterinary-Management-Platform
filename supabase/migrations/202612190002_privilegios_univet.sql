-- Permissões explícitas para uma instalação nova.
-- Não depende dos grants padrão da versão do Supabase.
-- A API administrativa usa service_role exclusivamente no backend.
REVOKE ALL ON TABLE
  public.agendamentos, public.animais, public.animal_tutores, public.audit_logs,
  public.consultas, public.estabelecimentos, public.mensagens_contato,
  public.perfis, public.permissoes_funcionarios, public.registros_auditoria,
  public.tutores, public.vacinacoes
FROM PUBLIC, anon, authenticated;

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON TABLE
  public.agendamentos, public.animais, public.consultas, public.tutores, public.vacinacoes
TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.animal_tutores TO authenticated;
GRANT SELECT ON TABLE public.perfis, public.estabelecimentos TO authenticated;
GRANT INSERT ON TABLE public.mensagens_contato TO anon, authenticated;
GRANT ALL ON TABLE
  public.agendamentos, public.animais, public.animal_tutores, public.audit_logs,
  public.consultas, public.estabelecimentos, public.mensagens_contato,
  public.perfis, public.permissoes_funcionarios, public.registros_auditoria,
  public.tutores, public.vacinacoes
TO service_role;

REVOKE ALL ON FUNCTION
  public.atualizar_data(), public.registrar_auditoria(), public.set_updated_at(),
  public.testar_identidade_auditoria(), public.validar_exclusao_logica(),
  public.criar_estabelecimento_inicial(text, public.tipo_estabelecimento, text, text, text, text),
  public.estabelecimento_atual(), public.tem_permissao_univet(uuid, text, text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.criar_estabelecimento_inicial(text, public.tipo_estabelecimento, text, text, text, text),
  public.estabelecimento_atual(), public.tem_permissao_univet(uuid, text, text)
TO authenticated;
GRANT EXECUTE ON FUNCTION
  public.atualizar_data(), public.registrar_auditoria(), public.set_updated_at(),
  public.testar_identidade_auditoria(), public.validar_exclusao_logica(),
  public.criar_estabelecimento_inicial(text, public.tipo_estabelecimento, text, text, text, text),
  public.estabelecimento_atual(), public.tem_permissao_univet(uuid, text, text)
TO service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL ON FUNCTIONS FROM anon, authenticated;
