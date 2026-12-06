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

-- RN09: casos de aceitação, rejeição e alteração nas tabelas de origem.
-- Fixtures com IDs explícitos: os dados do teste e objetos auxiliares
-- são removidos no ROLLBACK, sem avançar sequências.
BEGIN;
SET LOCAL client_min_messages = notice;

INSERT INTO carteirinha
    (id_carteirinha, id_paciente, id_convenio, numero, validade_inicio, validade_fim)
VALUES
    (-9101, 1, 1, 'TESTE-RN09-VALIDA', DATE '2198-01-01', DATE '2198-01-31'),
    (-9102, 2, 1, 'TESTE-RN09-OUTRO',  DATE '2198-01-01', DATE '2198-01-31'),
    (-9103, 1, 1, 'TESTE-RN09-VENCIDA',DATE '2197-01-01', DATE '2197-12-31'),
    (-9104, 1, 1, 'TESTE-RN09-FUTURA', DATE '2198-02-01', DATE '2198-12-31');

INSERT INTO consulta
    (id_consulta, id_paciente, id_medico, id_consultorio, id_recepcionista,
     data_hora_inicio, data_hora_fim, data_hora_agendamento, status)
VALUES
    (-9101, 1, 10, 1, 4, '2198-01-01 08:00', '2198-01-01 08:30', '2197-12-15', 'REALIZADA'),
    (-9102, 1, 10, 1, 4, '2198-01-31 08:00', '2198-01-31 08:30', '2197-12-15', 'REALIZADA'),
    (-9103, 1, 10, 1, 4, '2198-01-15 08:00', '2198-01-15 08:30', '2197-12-15', 'REALIZADA');

CREATE PROCEDURE pg_temp.testa_rejeicao_rn09(p_caso TEXT, p_sql TEXT)
LANGUAGE plpgsql AS $$
DECLARE
    v_restricao TEXT;
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS v_restricao = CONSTRAINT_NAME;
        IF v_restricao IS DISTINCT FROM 'rn09_carteirinha_valida' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'RN09 OK (barrado): %', p_caso;
        RETURN;
    END;
    RAISE EXCEPTION 'RN09 FALHOU: deveria barrar %', p_caso;
END;
$$;

INSERT INTO consulta_convenio (id_consulta, id_carteirinha)
VALUES (-9101, -9101), (-9102, -9101);
DO $$
BEGIN
    RAISE NOTICE 'RN09 OK (aceito): titular correto no primeiro e no último dia de validade.';
END;
$$;

CALL pg_temp.testa_rejeicao_rn09('carteirinha de outro paciente',
    'INSERT INTO consulta_convenio VALUES (-9103, -9102)');
CALL pg_temp.testa_rejeicao_rn09('carteirinha vencida',
    'INSERT INTO consulta_convenio VALUES (-9103, -9103)');
CALL pg_temp.testa_rejeicao_rn09('carteirinha ainda não vigente',
    'INSERT INTO consulta_convenio VALUES (-9103, -9104)');
CALL pg_temp.testa_rejeicao_rn09('troca da carteirinha no vínculo',
    'UPDATE consulta_convenio SET id_carteirinha = -9102 WHERE id_consulta = -9102');
CALL pg_temp.testa_rejeicao_rn09('troca do paciente da consulta',
    'UPDATE consulta SET id_paciente = 2 WHERE id_consulta = -9102');
CALL pg_temp.testa_rejeicao_rn09('nova data da consulta fora da validade',
    $$UPDATE consulta SET data_hora_inicio = '2198-02-01 08:00',
                            data_hora_fim = '2198-02-01 08:30'
       WHERE id_consulta = -9102$$);
CALL pg_temp.testa_rejeicao_rn09('troca de titular da carteirinha já vinculada',
    'UPDATE carteirinha SET id_paciente = 3 WHERE id_carteirinha = -9101');
CALL pg_temp.testa_rejeicao_rn09('encurtamento da validade exclui consulta vinculada',
    $$UPDATE carteirinha SET validade_fim = DATE '2198-01-30'
       WHERE id_carteirinha = -9101$$);

UPDATE consulta SET data_hora_inicio = '2198-01-30 08:00',
                    data_hora_fim = '2198-01-30 08:30'
WHERE id_consulta = -9102;
UPDATE carteirinha SET validade_fim = DATE '2198-01-30'
WHERE id_carteirinha = -9101;
DO $$
BEGIN
    RAISE NOTICE 'RN09 OK (aceito): alterações que preservam titularidade e validade.';
END;
$$;

ROLLBACK;
