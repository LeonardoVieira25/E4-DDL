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
