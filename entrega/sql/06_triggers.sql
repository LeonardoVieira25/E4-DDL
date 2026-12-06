-- ============================================================================
-- 06_triggers.sql
-- Script de Gatilhos e Regras de Negócio
-- ============================================================================

-- ----------------------------------------------------------------------------
-- GATILHO 1: RN05 - Limite Diário de Consultas por Médico
-- Regra: Um médico pode ter no máximo 15 consultas ativas (AGENDADA ou CONFIRMADA) por dia.
-- Por que não é restrição declarativa: CHECK só enxerga a linha sendo gravada,
--        UNIQUE e EXCLUDE só comparam pares de linhas; nenhum deles consegue contar
--        quantas outras consultas do médico existem no dia.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_checa_limite_consultas_medico()
RETURNS TRIGGER AS $$
DECLARE
    v_total_consultas INTEGER;
BEGIN
    IF NEW.status IN ('AGENDADA', 'CONFIRMADA') THEN
        SELECT COUNT(*)
        INTO v_total_consultas
        FROM consulta
        WHERE id_medico = NEW.id_medico
          AND data_hora_inicio >= DATE_TRUNC('day', NEW.data_hora_inicio)
          AND data_hora_inicio <  DATE_TRUNC('day', NEW.data_hora_inicio) + INTERVAL '1 day'
          AND status IN ('AGENDADA', 'CONFIRMADA')
          AND id_consulta <> COALESCE(NEW.id_consulta, -1);

        IF v_total_consultas >= 15 THEN
            RAISE EXCEPTION 'Violação da Regra RN05: O médico (ID: %) já atingiu o limite máximo de 15 consultas ativas na data %.',
                NEW.id_medico, DATE(NEW.data_hora_inicio);
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS tg_checa_limite_consultas_medico ON consulta;

CREATE TRIGGER tg_checa_limite_consultas_medico
BEFORE INSERT OR UPDATE ON consulta
FOR EACH ROW
EXECUTE FUNCTION fn_checa_limite_consultas_medico();

-- ----------------------------------------------------------------------------
-- GATILHO 2: RN09 - Titularidade e validade da carteirinha de convênio.
-- Uma consulta particular não tem linha em consulta_convenio. Se houver
-- vínculo, o paciente deve ser o titular da carteirinha e a data da consulta
-- deve estar entre validade_inicio e validade_fim (inclusive).
-- CHECK só valida a própria linha; as FKs asseguram que os registros
-- existem, mas não comparam seus pacientes nem testam o intervalo de datas.
-- A mesma função é acionada nas três tabelas para cobrir reatribuição de
-- paciente, mudança de data da consulta e alteração da validade/titular.
-- A validação vê o estado ao fim da instrução; para mudanças coordenadas
-- de várias instruções, a transação pode adiar as restrições da RN09.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION fn_checa_carteirinha_consulta()
RETURNS TRIGGER AS $$
DECLARE
    v_consulta INTEGER;
    v_carteirinha INTEGER;
    v_vinculo_invalido INTEGER;
BEGIN
    IF TG_TABLE_NAME IN ('consulta', 'consulta_convenio') THEN
        v_consulta := NEW.id_consulta;
    ELSE
        v_carteirinha := NEW.id_carteirinha;
    END IF;

    -- Ao inserir ou trocar um vínculo, impede que as linhas de origem sejam
    -- alteradas entre a leitura e o commit. As FKs validam IDs inexistentes.
    IF TG_TABLE_NAME = 'consulta_convenio' THEN
        PERFORM 1
        FROM consulta_convenio cc
        JOIN consulta c USING (id_consulta)
        JOIN carteirinha ca USING (id_carteirinha)
        WHERE cc.id_consulta = v_consulta
        FOR SHARE OF c, ca;
    END IF;

    IF v_consulta IS NOT NULL THEN
        SELECT cc.id_consulta INTO v_vinculo_invalido
        FROM consulta_convenio cc
        JOIN consulta c USING (id_consulta)
        JOIN carteirinha ca USING (id_carteirinha)
        WHERE cc.id_consulta = v_consulta
          AND (c.id_paciente <> ca.id_paciente
               OR c.data_hora_inicio::date NOT BETWEEN ca.validade_inicio AND ca.validade_fim);
    ELSE
        SELECT cc.id_consulta INTO v_vinculo_invalido
        FROM consulta_convenio cc
        JOIN consulta c USING (id_consulta)
        JOIN carteirinha ca USING (id_carteirinha)
        WHERE cc.id_carteirinha = v_carteirinha
          AND (c.id_paciente <> ca.id_paciente
               OR c.data_hora_inicio::date NOT BETWEEN ca.validade_inicio AND ca.validade_fim)
        ORDER BY cc.id_consulta
        LIMIT 1;
    END IF;

    IF FOUND THEN
        RAISE EXCEPTION 'RN09: carteirinha não pertence ao paciente ou não está vigente na data da consulta (ID: %).',
            v_vinculo_invalido
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'rn09_carteirinha_valida';
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS tg_rn09_vinculo ON consulta_convenio;
CREATE CONSTRAINT TRIGGER tg_rn09_vinculo
AFTER INSERT OR UPDATE OF id_consulta, id_carteirinha ON consulta_convenio
DEFERRABLE INITIALLY IMMEDIATE
FOR EACH ROW EXECUTE FUNCTION fn_checa_carteirinha_consulta();

DROP TRIGGER IF EXISTS tg_rn09_consulta ON consulta;
CREATE CONSTRAINT TRIGGER tg_rn09_consulta
AFTER UPDATE OF id_paciente, data_hora_inicio ON consulta
DEFERRABLE INITIALLY IMMEDIATE
FOR EACH ROW
WHEN (OLD.id_paciente IS DISTINCT FROM NEW.id_paciente
      OR OLD.data_hora_inicio::date IS DISTINCT FROM NEW.data_hora_inicio::date)
EXECUTE FUNCTION fn_checa_carteirinha_consulta();

DROP TRIGGER IF EXISTS tg_rn09_carteirinha ON carteirinha;
CREATE CONSTRAINT TRIGGER tg_rn09_carteirinha
AFTER UPDATE OF id_paciente, validade_inicio, validade_fim ON carteirinha
DEFERRABLE INITIALLY IMMEDIATE
FOR EACH ROW
WHEN (OLD.id_paciente IS DISTINCT FROM NEW.id_paciente
      OR OLD.validade_inicio IS DISTINCT FROM NEW.validade_inicio
      OR OLD.validade_fim IS DISTINCT FROM NEW.validade_fim)
EXECUTE FUNCTION fn_checa_carteirinha_consulta();
