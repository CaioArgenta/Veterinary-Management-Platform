-- UniVet: estrutura exportada do ambiente publicado em 19/12/2026.
-- Aplicar APENAS em uma instalação Supabase vazia. Não executar no projeto publicado.
-- Extensão necessária para a restrição EXCLUDE da agenda.
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;




SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";









CREATE TYPE "public"."status_agendamento" AS ENUM (
    'AGENDADO',
    'CONFIRMADO',
    'EM_ATENDIMENTO',
    'CONCLUIDO',
    'CANCELADO',
    'NAO_COMPARECEU'
);


ALTER TYPE "public"."status_agendamento" OWNER TO "postgres";


CREATE TYPE "public"."tipo_acao" AS ENUM (
    'INSERT',
    'UPDATE',
    'DELETE'
);


ALTER TYPE "public"."tipo_acao" OWNER TO "postgres";


CREATE TYPE "public"."tipo_agendamento" AS ENUM (
    'CONSULTA',
    'RETORNO',
    'VACINACAO',
    'PROCEDIMENTO',
    'OUTRO'
);


ALTER TYPE "public"."tipo_agendamento" OWNER TO "postgres";


CREATE TYPE "public"."tipo_especie" AS ENUM (
    'CANINO',
    'FELINO',
    'AVE',
    'ROEDOR',
    'REPTIL',
    'OUTRO'
);


ALTER TYPE "public"."tipo_especie" OWNER TO "postgres";


CREATE TYPE "public"."tipo_estabelecimento" AS ENUM (
    'CLINICA',
    'CONSULTORIO',
    'HOSPITAL',
    'AUTONOMO'
);


ALTER TYPE "public"."tipo_estabelecimento" OWNER TO "postgres";


CREATE TYPE "public"."tipo_sexo" AS ENUM (
    'MACHO',
    'FEMEA',
    'CASTRADO_MACHO',
    'CASTRADA_FEMEA',
    'INDEFINIDO'
);


ALTER TYPE "public"."tipo_sexo" OWNER TO "postgres";


CREATE TYPE "public"."tipo_usuario" AS ENUM (
    'ADMINISTRADOR',
    'VETERINARIO',
    'FUNCIONARIO'
);


ALTER TYPE "public"."tipo_usuario" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."atualizar_data"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
begin
    new.atualizado_em = now();
    return new;
end;
$$;


ALTER FUNCTION "public"."atualizar_data"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."criar_estabelecimento_inicial"("p_nome_estabelecimento" "text", "p_tipo_estabelecimento" "public"."tipo_estabelecimento", "p_nome_completo" "text", "p_email" "text", "p_telefone" "text", "p_crmv" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_estabelecimento_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Usuário não autenticado';
  end if;

  insert into public.estabelecimentos (
    nome,
    tipo,
    telefone,
    email
  )
  values (
    p_nome_estabelecimento,
    p_tipo_estabelecimento,
    p_telefone,
    p_email
  )
  returning id into v_estabelecimento_id;

  insert into public.perfis (
    id,
    estabelecimento_id,
    nome_completo,
    email,
    telefone,
    tipo,
    crmv
  )
  values (
    auth.uid(),
    v_estabelecimento_id,
    p_nome_completo,
    p_email,
    p_telefone,
    'ADMINISTRADOR',
    p_crmv
  );

  return v_estabelecimento_id;
end;
$$;


ALTER FUNCTION "public"."criar_estabelecimento_inicial"("p_nome_estabelecimento" "text", "p_tipo_estabelecimento" "public"."tipo_estabelecimento", "p_nome_completo" "text", "p_email" "text", "p_telefone" "text", "p_crmv" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."estabelecimento_atual"() RETURNS "uuid"
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT p.estabelecimento_id
    FROM public.perfis AS p
    WHERE p.id = (SELECT auth.uid())
      AND p.ativo = true;
$$;


ALTER FUNCTION "public"."estabelecimento_atual"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."registrar_auditoria"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
DECLARE
    v_usuario_id uuid;
    v_estabelecimento_id uuid;
BEGIN
    v_usuario_id := auth.uid();

    SELECT estabelecimento_id
    INTO v_estabelecimento_id
    FROM public.perfis
    WHERE id = v_usuario_id;

    v_estabelecimento_id := COALESCE(
        (to_jsonb(NEW)->>'estabelecimento_id')::uuid,
        (to_jsonb(OLD)->>'estabelecimento_id')::uuid,
        v_estabelecimento_id
    );

    INSERT INTO public.audit_logs (
        usuario_id,
        estabelecimento_id,
        acao,
        tabela,
        registro_id,
        dados_anteriores,
        dados_novos
    )
    VALUES (
        v_usuario_id,
        v_estabelecimento_id,
        TG_OP,
        TG_TABLE_NAME,
        COALESCE(NEW.id, OLD.id),
        to_jsonb(OLD),
        to_jsonb(NEW)
    );

    RETURN COALESCE(NEW, OLD);
END;
$$;


ALTER FUNCTION "public"."registrar_auditoria"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
begin
  new.updated_at = now();
  return new;
end;
$$;


ALTER FUNCTION "public"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."tem_permissao_univet"("p_estabelecimento" "uuid", "p_modulo" "text", "p_acao" "text") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.perfis p
        WHERE p.id = auth.uid()
        AND p.ativo = true
        AND p.estabelecimento_id = p_estabelecimento
        AND (
            p.tipo = 'ADMINISTRADOR'
            OR EXISTS (
                SELECT 1
                FROM public.permissoes_funcionarios pf
                WHERE pf.perfil_id = p.id
                AND pf.estabelecimento_id = p_estabelecimento
                AND pf.modulo = p_modulo
                AND pf.pode_visualizar = true
                AND CASE p_acao
                    WHEN 'visualizar' THEN pf.pode_visualizar
                    WHEN 'cadastrar' THEN pf.pode_cadastrar
                    WHEN 'editar' THEN pf.pode_editar
                    WHEN 'excluir' THEN pf.pode_excluir
                    ELSE false
                END
            )
        )
    );
$$;


ALTER FUNCTION "public"."tem_permissao_univet"("p_estabelecimento" "uuid", "p_modulo" "text", "p_acao" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."testar_identidade_auditoria"() RETURNS "jsonb"
    LANGUAGE "sql" STABLE
    AS $$
    SELECT jsonb_build_object(
        'usuario_id', auth.uid(),
        'papel', auth.role()
    );
$$;


ALTER FUNCTION "public"."testar_identidade_auditoria"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."validar_exclusao_logica"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
BEGIN
    IF current_user <> 'authenticated' THEN
        RETURN NEW;
    END IF;

    IF OLD.ativo IS TRUE AND NEW.ativo IS FALSE THEN

        IF NOT public.tem_permissao_univet(
            OLD.estabelecimento_id,
            TG_TABLE_NAME,
            'excluir'
        ) THEN
            RAISE EXCEPTION 'Usuário sem permissão para excluir.'
                USING ERRCODE = '42501';
        END IF;

        IF (
            to_jsonb(NEW) - ARRAY['ativo', 'atualizado_em']
        ) IS DISTINCT FROM (
            to_jsonb(OLD) - ARRAY['ativo', 'atualizado_em']
        )
        AND NOT public.tem_permissao_univet(
            OLD.estabelecimento_id,
            TG_TABLE_NAME,
            'editar'
        ) THEN
            RAISE EXCEPTION 'Usuário sem permissão para editar.'
                USING ERRCODE = '42501';
        END IF;

    ELSE

        IF NOT public.tem_permissao_univet(
            OLD.estabelecimento_id,
            TG_TABLE_NAME,
            'editar'
        ) THEN
            RAISE EXCEPTION 'Usuário sem permissão para editar.'
                USING ERRCODE = '42501';
        END IF;

    END IF;

    RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."validar_exclusao_logica"() OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."agendamentos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "animal_id" "uuid" NOT NULL,
    "veterinario_id" "uuid",
    "tipo" "public"."tipo_agendamento" DEFAULT 'CONSULTA'::"public"."tipo_agendamento" NOT NULL,
    "data" "date" NOT NULL,
    "horario_inicio" time without time zone NOT NULL,
    "horario_fim" time without time zone NOT NULL,
    "status" "public"."status_agendamento" DEFAULT 'AGENDADO'::"public"."status_agendamento" NOT NULL,
    "motivo" "text",
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "agendamentos_check" CHECK (("horario_fim" > "horario_inicio"))
);


ALTER TABLE "public"."agendamentos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."animais" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "nome" "text" NOT NULL,
    "especie" "public"."tipo_especie" NOT NULL,
    "raca" "text",
    "sexo" "public"."tipo_sexo" DEFAULT 'INDEFINIDO'::"public"."tipo_sexo" NOT NULL,
    "data_nascimento" "date",
    "peso" numeric(6,2),
    "microchip" "text",
    "observacoes" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "animais_peso_check" CHECK ((("peso" IS NULL) OR ("peso" >= (0)::numeric)))
);


ALTER TABLE "public"."animais" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."animal_tutores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "animal_id" "uuid" NOT NULL,
    "tutor_id" "uuid" NOT NULL,
    "principal" boolean DEFAULT false NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."animal_tutores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."audit_logs" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "acao" "text" NOT NULL,
    "tabela" "text" NOT NULL,
    "registro_id" "uuid",
    "dados_anteriores" "jsonb",
    "dados_novos" "jsonb",
    "criado_em" timestamp with time zone DEFAULT "now"(),
    "usuario_id" "uuid",
    "estabelecimento_id" "uuid"
);


ALTER TABLE "public"."audit_logs" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."consultas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "animal_id" "uuid" NOT NULL,
    "agendamento_id" "uuid",
    "veterinario_id" "uuid" NOT NULL,
    "data_hora" timestamp with time zone DEFAULT "now"() NOT NULL,
    "queixa" "text",
    "diagnostico" "text",
    "tratamento" "text",
    "observacoes" "text",
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."consultas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."estabelecimentos" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nome" "text" NOT NULL,
    "tipo" "public"."tipo_estabelecimento" NOT NULL,
    "telefone" "text",
    "email" "text",
    "cidade" "text",
    "estado" character(2),
    "ativo" boolean DEFAULT true NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."estabelecimentos" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."mensagens_contato" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nome" character varying(100) NOT NULL,
    "email" character varying(150) NOT NULL,
    "assunto" character varying(150) NOT NULL,
    "mensagem" "text" NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"()
);


ALTER TABLE "public"."mensagens_contato" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."perfis" (
    "id" "uuid" NOT NULL,
    "estabelecimento_id" "uuid",
    "nome_completo" "text" NOT NULL,
    "email" "text" NOT NULL,
    "telefone" "text",
    "tipo" "public"."tipo_usuario" DEFAULT 'FUNCIONARIO'::"public"."tipo_usuario" NOT NULL,
    "crmv" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "foto_path" "text"
);


ALTER TABLE "public"."perfis" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."permissoes_funcionarios" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "perfil_id" "uuid" NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "modulo" "text" NOT NULL,
    "pode_visualizar" boolean DEFAULT false NOT NULL,
    "pode_cadastrar" boolean DEFAULT false NOT NULL,
    "pode_editar" boolean DEFAULT false NOT NULL,
    "pode_excluir" boolean DEFAULT false NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."permissoes_funcionarios" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."registros_auditoria" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid",
    "usuario_id" "uuid",
    "acao" "public"."tipo_acao" NOT NULL,
    "tabela" "text" NOT NULL,
    "registro_id" "uuid",
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "dados_anteriores" "jsonb",
    "dados_novos" "jsonb"
);


ALTER TABLE "public"."registros_auditoria" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."tutores" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "nome_completo" "text" NOT NULL,
    "cpf" "text",
    "telefone" "text",
    "email" "text",
    "endereco" "text",
    "ativo" boolean DEFAULT true NOT NULL,
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."tutores" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."vacinacoes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "estabelecimento_id" "uuid" NOT NULL,
    "animal_id" "uuid" NOT NULL,
    "veterinario_id" "uuid",
    "nome_vacina" "text" NOT NULL,
    "data_aplicacao" "date" NOT NULL,
    "proxima_dose" "date",
    "observacoes" "text",
    "criado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    "atualizado_em" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "vacinacoes_check" CHECK ((("proxima_dose" IS NULL) OR ("proxima_dose" >= "data_aplicacao")))
);


ALTER TABLE "public"."vacinacoes" OWNER TO "postgres";


ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "agendamentos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."animais"
    ADD CONSTRAINT "animais_microchip_key" UNIQUE ("microchip");



ALTER TABLE ONLY "public"."animais"
    ADD CONSTRAINT "animais_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "animal_tutores_animal_id_tutor_id_key" UNIQUE ("animal_id", "tutor_id");



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "animal_tutores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."audit_logs"
    ADD CONSTRAINT "audit_logs_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "consultas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."estabelecimentos"
    ADD CONSTRAINT "estabelecimentos_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "impedir_conflito_agendamento" EXCLUDE USING "gist" ("estabelecimento_id" WITH =, "veterinario_id" WITH =, "tsrange"(("data" + "horario_inicio"), ("data" + "horario_fim"), '[)'::"text") WITH &&) WHERE ((("veterinario_id" IS NOT NULL) AND ("status" <> ALL (ARRAY['CANCELADO'::"public"."status_agendamento", 'NAO_COMPARECEU'::"public"."status_agendamento"]))));



ALTER TABLE ONLY "public"."mensagens_contato"
    ADD CONSTRAINT "mensagens_contato_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."perfis"
    ADD CONSTRAINT "perfis_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."permissoes_funcionarios"
    ADD CONSTRAINT "permissoes_funcionarios_perfil_id_modulo_key" UNIQUE ("perfil_id", "modulo");



ALTER TABLE ONLY "public"."permissoes_funcionarios"
    ADD CONSTRAINT "permissoes_funcionarios_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."registros_auditoria"
    ADD CONSTRAINT "registros_auditoria_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."tutores"
    ADD CONSTRAINT "tutores_estabelecimento_id_cpf_key" UNIQUE ("estabelecimento_id", "cpf");



ALTER TABLE ONLY "public"."tutores"
    ADD CONSTRAINT "tutores_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "uq_agendamentos_estabelecimento_id" UNIQUE ("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."animais"
    ADD CONSTRAINT "uq_animais_estabelecimento_id" UNIQUE ("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."perfis"
    ADD CONSTRAINT "uq_perfis_estabelecimento_id" UNIQUE ("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."tutores"
    ADD CONSTRAINT "uq_tutores_estabelecimento_id" UNIQUE ("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "vacinacoes_pkey" PRIMARY KEY ("id");



CREATE INDEX "idx_permissoes_funcionarios_estabelecimento" ON "public"."permissoes_funcionarios" USING "btree" ("estabelecimento_id");



CREATE INDEX "idx_permissoes_funcionarios_perfil" ON "public"."permissoes_funcionarios" USING "btree" ("perfil_id");



CREATE INDEX "indice_agendamentos_estabelecimento_data" ON "public"."agendamentos" USING "btree" ("estabelecimento_id", "data");



CREATE INDEX "indice_animais_estabelecimento" ON "public"."animais" USING "btree" ("estabelecimento_id");



CREATE INDEX "indice_animais_nome" ON "public"."animais" USING "btree" ("estabelecimento_id", "nome");



CREATE UNIQUE INDEX "indice_animal_tutor_principal" ON "public"."animal_tutores" USING "btree" ("animal_id") WHERE ("principal" = true);



CREATE INDEX "indice_auditoria_estabelecimento" ON "public"."registros_auditoria" USING "btree" ("estabelecimento_id", "criado_em");



CREATE INDEX "indice_consultas_animal" ON "public"."consultas" USING "btree" ("animal_id");



CREATE INDEX "indice_tutores_cpf" ON "public"."tutores" USING "btree" ("cpf");



CREATE INDEX "indice_tutores_estabelecimento" ON "public"."tutores" USING "btree" ("estabelecimento_id");



CREATE INDEX "indice_vacinacoes_animal" ON "public"."vacinacoes" USING "btree" ("animal_id");



CREATE OR REPLACE TRIGGER "atualizar_agendamentos" BEFORE UPDATE ON "public"."agendamentos" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_animais" BEFORE UPDATE ON "public"."animais" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_consultas" BEFORE UPDATE ON "public"."consultas" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_estabelecimentos" BEFORE UPDATE ON "public"."estabelecimentos" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_perfis" BEFORE UPDATE ON "public"."perfis" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_tutores" BEFORE UPDATE ON "public"."tutores" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "atualizar_vacinacoes" BEFORE UPDATE ON "public"."vacinacoes" FOR EACH ROW EXECUTE FUNCTION "public"."atualizar_data"();



CREATE OR REPLACE TRIGGER "auditoria_agendamentos" AFTER INSERT OR DELETE OR UPDATE ON "public"."agendamentos" FOR EACH ROW EXECUTE FUNCTION "public"."registrar_auditoria"();



CREATE OR REPLACE TRIGGER "auditoria_animais" AFTER INSERT OR DELETE OR UPDATE ON "public"."animais" FOR EACH ROW EXECUTE FUNCTION "public"."registrar_auditoria"();



CREATE OR REPLACE TRIGGER "auditoria_consultas" AFTER INSERT OR DELETE OR UPDATE ON "public"."consultas" FOR EACH ROW EXECUTE FUNCTION "public"."registrar_auditoria"();



CREATE OR REPLACE TRIGGER "auditoria_tutores" AFTER INSERT OR DELETE OR UPDATE ON "public"."tutores" FOR EACH ROW EXECUTE FUNCTION "public"."registrar_auditoria"();



CREATE OR REPLACE TRIGGER "auditoria_vacinacoes" AFTER INSERT OR DELETE OR UPDATE ON "public"."vacinacoes" FOR EACH ROW EXECUTE FUNCTION "public"."registrar_auditoria"();



CREATE OR REPLACE TRIGGER "validar_exclusao_animais" BEFORE UPDATE ON "public"."animais" FOR EACH ROW EXECUTE FUNCTION "public"."validar_exclusao_logica"();



CREATE OR REPLACE TRIGGER "validar_exclusao_tutores" BEFORE UPDATE ON "public"."tutores" FOR EACH ROW EXECUTE FUNCTION "public"."validar_exclusao_logica"();



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "agendamentos_animal_id_fkey" FOREIGN KEY ("animal_id") REFERENCES "public"."animais"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "agendamentos_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "agendamentos_veterinario_id_fkey" FOREIGN KEY ("veterinario_id") REFERENCES "public"."perfis"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."animais"
    ADD CONSTRAINT "animais_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "animal_tutores_animal_id_fkey" FOREIGN KEY ("animal_id") REFERENCES "public"."animais"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "animal_tutores_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "animal_tutores_tutor_id_fkey" FOREIGN KEY ("tutor_id") REFERENCES "public"."tutores"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "consultas_agendamento_id_fkey" FOREIGN KEY ("agendamento_id") REFERENCES "public"."agendamentos"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "consultas_animal_id_fkey" FOREIGN KEY ("animal_id") REFERENCES "public"."animais"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "consultas_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "consultas_veterinario_id_fkey" FOREIGN KEY ("veterinario_id") REFERENCES "public"."perfis"("id");



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "fk_agendamentos_animal_clinica" FOREIGN KEY ("estabelecimento_id", "animal_id") REFERENCES "public"."animais"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."agendamentos"
    ADD CONSTRAINT "fk_agendamentos_veterinario_clinica" FOREIGN KEY ("estabelecimento_id", "veterinario_id") REFERENCES "public"."perfis"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "fk_animal_tutores_animal_clinica" FOREIGN KEY ("estabelecimento_id", "animal_id") REFERENCES "public"."animais"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."animal_tutores"
    ADD CONSTRAINT "fk_animal_tutores_tutor_clinica" FOREIGN KEY ("estabelecimento_id", "tutor_id") REFERENCES "public"."tutores"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "fk_consultas_agendamento_clinica" FOREIGN KEY ("estabelecimento_id", "agendamento_id") REFERENCES "public"."agendamentos"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "fk_consultas_animal_clinica" FOREIGN KEY ("estabelecimento_id", "animal_id") REFERENCES "public"."animais"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."consultas"
    ADD CONSTRAINT "fk_consultas_veterinario_clinica" FOREIGN KEY ("estabelecimento_id", "veterinario_id") REFERENCES "public"."perfis"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."permissoes_funcionarios"
    ADD CONSTRAINT "fk_permissoes_perfil_clinica" FOREIGN KEY ("estabelecimento_id", "perfil_id") REFERENCES "public"."perfis"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "fk_vacinacoes_animal_clinica" FOREIGN KEY ("estabelecimento_id", "animal_id") REFERENCES "public"."animais"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "fk_vacinacoes_veterinario_clinica" FOREIGN KEY ("estabelecimento_id", "veterinario_id") REFERENCES "public"."perfis"("estabelecimento_id", "id");



ALTER TABLE ONLY "public"."perfis"
    ADD CONSTRAINT "perfis_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."perfis"
    ADD CONSTRAINT "perfis_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."permissoes_funcionarios"
    ADD CONSTRAINT "permissoes_funcionarios_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."permissoes_funcionarios"
    ADD CONSTRAINT "permissoes_funcionarios_perfil_id_fkey" FOREIGN KEY ("perfil_id") REFERENCES "public"."perfis"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."registros_auditoria"
    ADD CONSTRAINT "registros_auditoria_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."registros_auditoria"
    ADD CONSTRAINT "registros_auditoria_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."tutores"
    ADD CONSTRAINT "tutores_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "vacinacoes_animal_id_fkey" FOREIGN KEY ("animal_id") REFERENCES "public"."animais"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "vacinacoes_estabelecimento_id_fkey" FOREIGN KEY ("estabelecimento_id") REFERENCES "public"."estabelecimentos"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."vacinacoes"
    ADD CONSTRAINT "vacinacoes_veterinario_id_fkey" FOREIGN KEY ("veterinario_id") REFERENCES "public"."perfis"("id") ON DELETE SET NULL;



CREATE POLICY "Permitir envio de contato" ON "public"."mensagens_contato" FOR INSERT TO "authenticated", "anon" WITH CHECK (true);



ALTER TABLE "public"."agendamentos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "agendamentos_acesso" ON "public"."agendamentos" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."animais" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "animais_acesso" ON "public"."animais" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."animal_tutores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "animal_tutores_acesso" ON "public"."animal_tutores" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."audit_logs" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "auditoria_visualizar" ON "public"."registros_auditoria" FOR SELECT USING (("estabelecimento_id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."consultas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "consultas_acesso" ON "public"."consultas" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."estabelecimentos" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "estabelecimentos_atualizar" ON "public"."estabelecimentos" FOR UPDATE USING (("id" = "public"."estabelecimento_atual"()));



CREATE POLICY "estabelecimentos_inserir" ON "public"."estabelecimentos" FOR INSERT WITH CHECK (("auth"."uid"() IS NOT NULL));



CREATE POLICY "estabelecimentos_visualizar" ON "public"."estabelecimentos" FOR SELECT USING (("id" = "public"."estabelecimento_atual"()));



ALTER TABLE "public"."mensagens_contato" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."perfis" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "perfis_atualizar" ON "public"."perfis" FOR UPDATE USING (("id" = "auth"."uid"()));



CREATE POLICY "perfis_inserir" ON "public"."perfis" FOR INSERT WITH CHECK (("id" = "auth"."uid"()));



CREATE POLICY "perfis_visualizar" ON "public"."perfis" FOR SELECT USING ((("id" = "auth"."uid"()) OR ("estabelecimento_id" = "public"."estabelecimento_atual"())));



ALTER TABLE "public"."permissoes_funcionarios" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."registros_auditoria" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."tutores" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "tutores_acesso" ON "public"."tutores" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



CREATE POLICY "univet_cadastrar" ON "public"."agendamentos" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'agenda'::"text", 'cadastrar'::"text"));



CREATE POLICY "univet_cadastrar" ON "public"."animais" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'cadastrar'::"text"));



CREATE POLICY "univet_cadastrar" ON "public"."animal_tutores" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK (("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'cadastrar'::"text") OR "public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text")));



CREATE POLICY "univet_cadastrar" ON "public"."consultas" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'consultas'::"text", 'cadastrar'::"text"));



CREATE POLICY "univet_cadastrar" ON "public"."tutores" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'tutores'::"text", 'cadastrar'::"text"));



CREATE POLICY "univet_cadastrar" ON "public"."vacinacoes" AS RESTRICTIVE FOR INSERT TO "authenticated" WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'vacinacao'::"text", 'cadastrar'::"text"));



CREATE POLICY "univet_editar" ON "public"."agendamentos" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING ("public"."tem_permissao_univet"("estabelecimento_id", 'agenda'::"text", 'editar'::"text")) WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'agenda'::"text", 'editar'::"text"));



CREATE POLICY "univet_editar" ON "public"."animais" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING (("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text") OR "public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'excluir'::"text"))) WITH CHECK (("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text") OR "public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'excluir'::"text")));



CREATE POLICY "univet_editar" ON "public"."animal_tutores" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING ("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text")) WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text"));



CREATE POLICY "univet_editar" ON "public"."consultas" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING ("public"."tem_permissao_univet"("estabelecimento_id", 'consultas'::"text", 'editar'::"text")) WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'consultas'::"text", 'editar'::"text"));



CREATE POLICY "univet_editar" ON "public"."tutores" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING (("public"."tem_permissao_univet"("estabelecimento_id", 'tutores'::"text", 'editar'::"text") OR "public"."tem_permissao_univet"("estabelecimento_id", 'tutores'::"text", 'excluir'::"text"))) WITH CHECK (("public"."tem_permissao_univet"("estabelecimento_id", 'tutores'::"text", 'editar'::"text") OR "public"."tem_permissao_univet"("estabelecimento_id", 'tutores'::"text", 'excluir'::"text")));



CREATE POLICY "univet_editar" ON "public"."vacinacoes" AS RESTRICTIVE FOR UPDATE TO "authenticated" USING ("public"."tem_permissao_univet"("estabelecimento_id", 'vacinacao'::"text", 'editar'::"text")) WITH CHECK ("public"."tem_permissao_univet"("estabelecimento_id", 'vacinacao'::"text", 'editar'::"text"));



CREATE POLICY "univet_excluir" ON "public"."agendamentos" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (false);



CREATE POLICY "univet_excluir" ON "public"."animais" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (false);



CREATE POLICY "univet_excluir" ON "public"."animal_tutores" AS RESTRICTIVE FOR DELETE TO "authenticated" USING ("public"."tem_permissao_univet"("estabelecimento_id", 'animais'::"text", 'editar'::"text"));



CREATE POLICY "univet_excluir" ON "public"."consultas" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (false);



CREATE POLICY "univet_excluir" ON "public"."tutores" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (false);



CREATE POLICY "univet_excluir" ON "public"."vacinacoes" AS RESTRICTIVE FOR DELETE TO "authenticated" USING (false);



ALTER TABLE "public"."vacinacoes" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "vacinacoes_acesso" ON "public"."vacinacoes" USING (("estabelecimento_id" = "public"."estabelecimento_atual"())) WITH CHECK (("estabelecimento_id" = "public"."estabelecimento_atual"()));



-- Restaurar configurações de sessão. As permissões explícitas estão na próxima migração.
RESET search_path;
RESET check_function_bodies;
RESET row_security;
RESET client_min_messages;
RESET statement_timeout;
RESET lock_timeout;
RESET idle_in_transaction_session_timeout;
