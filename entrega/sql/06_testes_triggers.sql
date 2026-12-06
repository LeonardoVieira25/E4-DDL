-- Teste da RN05. Execute depois de 06_triggers.sql, em um banco de teste
-- carregado com 02_carga.sql. O ROLLBACK desfaz os agendamentos de teste.
BEGIN;

-- TESTES DO GATILHO 1 (RN05)
-- CASO QUE PASSA: 15 consultas ativas no mesmo dia para o médico 10 (pacientes
--                 diferentes, para não violar RN04).
-- CASO BARRADO:   a 16ª consulta ativa no mesmo dia.

DO $$
DECLARE
    i INT;
    v_total INT;
    v_barrou BOOLEAN := FALSE;
    v_msg TEXT;
BEGIN
    FOR i IN 1..15 LOOP
        INSERT INTO consulta (
            id_paciente, id_medico, id_consultorio, id_recepcionista,
            data_hora_inicio, data_hora_fim, status, data_hora_agendamento
        ) VALUES (
            i, 10, ((i - 1) % 5) + 1, 4,
            '2199-01-15 08:00:00'::timestamp + (i * 30 || ' minutes')::interval,
            '2199-01-15 08:25:00'::timestamp + (i * 30 || ' minutes')::interval,
            'AGENDADA', NOW()
        );
    END LOOP;

    SELECT COUNT(*) INTO v_total
    FROM consulta
    WHERE id_medico = 10
      AND data_hora_inicio >= '2199-01-15' AND data_hora_inicio < '2199-01-16'
      AND status IN ('AGENDADA', 'CONFIRMADA');

    IF v_total <> 15 THEN
        RAISE EXCEPTION 'FALHA NO TESTE QUE PASSA (RN05): esperadas 15 consultas no dia, encontradas %.', v_total;
    END IF;
    RAISE NOTICE 'SUCESSO NO TESTE QUE PASSA (RN05): 15 consultas ativas inseridas para o médico 10 em 2199-01-15.';

    BEGIN
        INSERT INTO consulta (
            id_paciente, id_medico, id_consultorio, id_recepcionista,
            data_hora_inicio, data_hora_fim, status, data_hora_agendamento
        ) VALUES (
            16, 10, 1, 4,
            '2199-01-15 16:00:00', '2199-01-15 16:25:00', 'AGENDADA', NOW()
        );
    EXCEPTION WHEN OTHERS THEN
        v_barrou := TRUE;
        v_msg := SQLERRM;
    END;

    IF NOT v_barrou THEN
        RAISE EXCEPTION 'FALHA NO TESTE BARRADO (RN05): a 16ª consulta deveria ter sido bloqueada pelo gatilho!';
    ELSIF v_msg NOT LIKE '%RN05%' THEN
        RAISE EXCEPTION 'FALHA NO TESTE BARRADO (RN05): a inserção foi barrada por outro motivo -> %', v_msg;
    END IF;
    RAISE NOTICE 'SUCESSO NO TESTE BARRADO (RN05): Exceção capturada corretamente -> %', v_msg;
END $$;

ROLLBACK;
