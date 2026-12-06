-- =====================================================================
-- Os comentários indicam, para cada teste: a regra verificada (RF da
-- seção 2, RN da seção 3, R da seção 5 ou normalização da seção 6),
-- o resultado esperado e a mensagem de erro devolvida pelo PostgreSQL.
-- As mensagens estão como aparecem com lc_messages em inglês; em um
-- servidor configurado em português o texto vem traduzido (ex.: "a nova
-- linha da relação ... viola a restrição de verificação ..."), mas o
-- código SQLSTATE e o nome da restrição são os mesmos.
-- =====================================================================

SET client_min_messages = notice;

-- ---------------------------------------------------------------------
-- Infraestrutura dos testes (objetos temporários da sessão)
-- ---------------------------------------------------------------------
CREATE TEMP TABLE resultado_teste (
    teste     TEXT PRIMARY KEY,
    situacao  TEXT NOT NULL,
    detalhe   TEXT
);

-- Teste negativo: o comando deve falhar com o SQLSTATE e a restrição dados.
-- Para duas FKs ON DELETE RESTRICT, 23001 também é aceito quando o servidor
-- distingue a violação de RESTRICT da violação genérica de FK (23503).
CREATE PROCEDURE pg_temp.espera_erro(p_teste TEXT, p_comando TEXT,
                                     p_sqlstate TEXT, p_restricao TEXT,
                                     p_sqlstate_alternativo TEXT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_estado TEXT; v_msg TEXT; v_restr TEXT;
BEGIN
    BEGIN
        EXECUTE p_comando;
        RAISE EXCEPTION 'comando aceito' USING ERRCODE = 'ZZ001';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_estado = RETURNED_SQLSTATE,
                                v_msg    = MESSAGE_TEXT,
                                v_restr  = CONSTRAINT_NAME;
    END;
    IF v_estado = 'ZZ001' THEN
        INSERT INTO resultado_teste VALUES (p_teste, 'FALHOU', 'o comando foi aceito, mas deveria ser rejeitado');
        RAISE NOTICE '% FALHOU: o comando foi aceito, mas deveria ser rejeitado', p_teste;
    ELSIF (v_estado = p_sqlstate OR v_estado = p_sqlstate_alternativo)
          AND (p_restricao IS NULL OR v_restr = p_restricao) THEN
        INSERT INTO resultado_teste VALUES (p_teste, 'OK', v_msg);
        RAISE NOTICE '% OK [%] %', p_teste, v_estado, v_msg;
    ELSE
        INSERT INTO resultado_teste VALUES (p_teste, 'FALHOU',
            format('esperado %s/%s, obtido %s/%s: %s', p_sqlstate, p_restricao, v_estado, v_restr, v_msg));
        RAISE NOTICE '% FALHOU: esperado %/%, obtido %/%: %',
            p_teste, p_sqlstate, p_restricao, v_estado, v_restr, v_msg;
    END IF;
END $$;

-- Teste positivo: os comandos devem ser aceitos e, se informada, a consulta
-- de verificação deve devolver o valor esperado. Tudo é desfeito no final.
CREATE PROCEDURE pg_temp.verifica(p_teste TEXT, p_comandos TEXT[],
                                  p_consulta TEXT DEFAULT NULL, p_esperado BIGINT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_cmd TEXT; v_valor BIGINT; v_estado TEXT; v_msg TEXT;
BEGIN
    BEGIN
        FOREACH v_cmd IN ARRAY p_comandos LOOP
            EXECUTE v_cmd;
        END LOOP;
        IF p_consulta IS NOT NULL THEN
            EXECUTE p_consulta INTO v_valor;
            IF v_valor IS DISTINCT FROM p_esperado THEN
                RAISE EXCEPTION 'verificação devolveu %, esperado %', v_valor, p_esperado
                    USING ERRCODE = 'ZZ003';
            END IF;
        END IF;
        RAISE EXCEPTION 'desfazer' USING ERRCODE = 'ZZ002';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_estado = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
    END;
    IF v_estado = 'ZZ002' THEN
        INSERT INTO resultado_teste VALUES (p_teste, 'OK', 'comando aceito');
        RAISE NOTICE '% OK: comando aceito%', p_teste,
            CASE WHEN p_consulta IS NULL THEN '' ELSE ' e efeito conferido' END;
    ELSE
        INSERT INTO resultado_teste VALUES (p_teste, 'FALHOU', v_msg);
        RAISE NOTICE '% FALHOU: %', p_teste, v_msg;
    END IF;
END $$;

-- Atalho para teste positivo de um único comando.
CREATE PROCEDURE pg_temp.espera_sucesso(p_teste TEXT, p_comando TEXT)
LANGUAGE plpgsql AS $$
BEGIN
    CALL pg_temp.verifica(p_teste, ARRAY[p_comando]);
END $$;

-- Consulta usada como base em vários testes: a primeira consulta AGENDADA
-- de um médico do turno da manhã (ids 10 a 29). O parceiro de consultório
-- dele no turno da tarde é o médico id + 20.
CREATE TEMP TABLE base AS
SELECT * FROM consulta
WHERE id_consulta = (SELECT min(id_consulta) FROM consulta
                     WHERE status = 'AGENDADA' AND id_medico BETWEEN 10 AND 29);

-- =====================================================================
-- RF01 - Cadastro de usuários com perfil (generalização de USUÁRIO)
-- =====================================================================

-- T01 | Regra: RF01 (usuário com perfil administrador, médico ou recepcionista) / R13
-- Ação: cadastrar usuário com perfil inexistente.
-- Esperado: ERRO 23514 em ck_usuario_perfil.
-- Mensagem do SGBD: ERROR:  new row for relation "usuario" violates check constraint "ck_usuario_perfil"
CALL pg_temp.espera_erro('T01',
    $$INSERT INTO usuario (nome, login, senha_hash, email, perfil)
      VALUES ('Teste', 'teste01', 'x', 'teste01@clinica.exemplo.br', 'ENFERMEIRO')$$,
    '23514', 'ck_usuario_perfil');

-- T02 | Regra: RF01 (login do usuário é único)
-- Ação: cadastrar usuário com login já existente ('med1').
-- Esperado: ERRO 23505 em uq_usuario_login.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_usuario_login"
CALL pg_temp.espera_erro('T02',
    $$INSERT INTO usuario (nome, login, senha_hash, email, perfil)
      VALUES ('Teste', 'med1', 'x', 'outro@clinica.exemplo.br', 'MEDICO')$$,
    '23505', 'uq_usuario_login');

-- T03 | Regra: RF01 (identificação única do usuário: chave primária)
-- Ação: inserir usuário com id_usuario já existente (1).
-- Esperado: ERRO 23505 em pk_usuario.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "pk_usuario"
CALL pg_temp.espera_erro('T03',
    $$INSERT INTO usuario (id_usuario, nome, login, senha_hash, email, perfil)
      VALUES (1, 'Teste', 'teste03', 'x', 'teste03@clinica.exemplo.br', 'ADMINISTRADOR')$$,
    '23505', 'pk_usuario');

-- T04 | Regra: RF01 (cada usuário tem exatamente um perfil: especialização exclusiva)
-- Ação: cadastrar como médico o usuário 4, cujo perfil é RECEPCIONISTA.
-- Esperado: ERRO 23503 em fk_medico_usuario (o par (4, 'MEDICO') não existe em usuario).
-- Mensagem do SGBD: ERROR:  insert or update on table "medico" violates foreign key constraint "fk_medico_usuario"
CALL pg_temp.espera_erro('T04',
    $$INSERT INTO medico (id_usuario, crm, uf_crm, telefone)
      VALUES (4, '99999', 'MG', '(32) 99999-0000')$$,
    '23503', 'fk_medico_usuario');

-- T05 | Regra: RF01 (especialização exclusiva: a coluna perfil da subclasse é fixa)
-- Ação: inserir em medico com perfil diferente de 'MEDICO'.
-- Esperado: ERRO 23514 em ck_medico_perfil.
-- Mensagem do SGBD: ERROR:  new row for relation "medico" violates check constraint "ck_medico_perfil"
CALL pg_temp.espera_erro('T05',
    $$INSERT INTO medico (id_usuario, perfil, crm, uf_crm, telefone)
      VALUES (4, 'RECEPCIONISTA', '99999', 'MG', '(32) 99999-0000')$$,
    '23514', 'ck_medico_perfil');

-- T06 | Regra: RF01 (ação referencial ON DELETE CASCADE de usuario para a subclasse)
-- Ação: criar um administrador novo e depois excluir o usuário.
-- Esperado: aceito; a linha em administrador é removida junto (contagem = 0).
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.verifica('T06',
    ARRAY[$$INSERT INTO usuario (id_usuario, nome, login, senha_hash, email, perfil)
            VALUES (900, 'Admin Temporário', 'admin900', 'x', 'admin900@clinica.exemplo.br', 'ADMINISTRADOR')$$,
          $$INSERT INTO administrador (id_usuario) VALUES (900)$$,
          $$DELETE FROM usuario WHERE id_usuario = 900$$],
    $$SELECT count(*) FROM administrador WHERE id_usuario = 900$$, 0);

-- =====================================================================
-- RF02 - Cadastro de pacientes e responsáveis legais
-- =====================================================================

-- T07 | Regra: RF02 (CPF do paciente) / R13 (CPF com 11 dígitos)
-- Ação: cadastrar paciente com CPF contendo pontuação.
-- Esperado: ERRO 23514 em ck_paciente_cpf.
-- Mensagem do SGBD: ERROR:  new row for relation "paciente" violates check constraint "ck_paciente_cpf"
CALL pg_temp.espera_erro('T07',
    $$INSERT INTO paciente (cpf, nome, data_nascimento, telefone, logradouro, numero, bairro, cep)
      VALUES ('123.456.789', 'Teste', '1990-01-01', '(32) 90000-0000', 'Rua A', '1', 'Centro', '36000001')$$,
    '23514', 'ck_paciente_cpf');

-- T08 | Regra: RF02 (CPF identifica o paciente: único)
-- Ação: cadastrar paciente com o CPF do paciente 1.
-- Esperado: ERRO 23505 em uq_paciente_cpf.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_paciente_cpf"
CALL pg_temp.espera_erro('T08',
    $$INSERT INTO paciente (cpf, nome, data_nascimento, telefone, logradouro, numero, bairro, cep)
      SELECT cpf, 'Teste', '1990-01-01', '(32) 90000-0000', 'Rua A', '1', 'Centro', '36000001'
      FROM paciente WHERE id_paciente = 1$$,
    '23505', 'uq_paciente_cpf');

-- T09 | Regra: RF02 (nome do paciente é obrigatório)
-- Ação: cadastrar paciente sem nome.
-- Esperado: ERRO 23502 (NOT NULL) na coluna nome.
-- Mensagem do SGBD: ERROR:  null value in column "nome" of relation "paciente" violates not-null constraint
CALL pg_temp.espera_erro('T09',
    $$INSERT INTO paciente (cpf, nome, data_nascimento, telefone, logradouro, numero, bairro, cep)
      VALUES ('99999999999', NULL, '1990-01-01', '(32) 90000-0000', 'Rua A', '1', 'Centro', '36000001')$$,
    '23502', NULL);

-- T10 | Regra: RF02 (vínculo paciente-responsável só com responsável cadastrado)
-- Ação: vincular o paciente 7 a um responsável inexistente.
-- Esperado: ERRO 23503 em fk_pacresp_responsavel.
-- Mensagem do SGBD: ERROR:  insert or update on table "paciente_responsavel" violates foreign key constraint "fk_pacresp_responsavel"
CALL pg_temp.espera_erro('T10',
    $$INSERT INTO paciente_responsavel (id_paciente, id_responsavel, parentesco)
      VALUES (7, 999999, 'Mãe')$$,
    '23503', 'fk_pacresp_responsavel');

-- T11 | Regra: RF10 (prontuário preservado) - ação ON DELETE RESTRICT
-- Ação: excluir um paciente que tem consultas (paciente 3, sem carteirinha).
-- Esperado: ERRO 23503 ou 23001 em fk_consulta_paciente (o histórico impede a exclusão).
-- Mensagem do SGBD: ERROR:  update or delete on table "paciente" violates foreign key constraint "fk_consulta_paciente" on table "consulta"
CALL pg_temp.espera_erro('T11',
    $$DELETE FROM paciente WHERE id_paciente = 3$$,
    '23503', 'fk_consulta_paciente', '23001');

-- T53 | Regra: RF02 (endereço do paciente) / normalização cep -> cidade, uf (seção 6.4)
-- Ação: cadastrar paciente com um CEP que não está na tabela cep.
-- Esperado: ERRO 23503 em fk_paciente_cep.
-- Mensagem do SGBD: ERROR:  insert or update on table "paciente" violates foreign key constraint "fk_paciente_cep"
CALL pg_temp.espera_erro('T53',
    $$INSERT INTO paciente (cpf, nome, data_nascimento, telefone, logradouro, numero, bairro, cep)
      VALUES ('99999999998', 'Teste', '1990-01-01', '(32) 90000-0000', 'Rua A', '1', 'Centro', '99999999')$$,
    '23503', 'fk_paciente_cep');

-- T54 | Regra: normalização cep -> cidade, uf (seção 6.4)
-- Ação: cadastrar de novo o CEP 36000001 (Juiz de Fora/MG) como se fosse de outra cidade.
-- Esperado: ERRO 23505 em pk_cep (um CEP pertence a uma única cidade e UF).
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "pk_cep"
CALL pg_temp.espera_erro('T54',
    $$INSERT INTO cep (cep, cidade, uf) VALUES ('36000001', 'Rio de Janeiro', 'RJ')$$,
    '23505', 'pk_cep');

-- =====================================================================
-- RF03 / RN09 - Convênios e carteirinhas
-- =====================================================================

-- T12 | Regra: RF03 (período de validade da carteirinha) / R14
-- Ação: cadastrar carteirinha com fim da validade anterior ao início.
-- Esperado: ERRO 23514 em ck_carteirinha_validade.
-- Mensagem do SGBD: ERROR:  new row for relation "carteirinha" violates check constraint "ck_carteirinha_validade"
CALL pg_temp.espera_erro('T12',
    $$INSERT INTO carteirinha (id_paciente, id_convenio, numero, validade_inicio, validade_fim)
      VALUES (3, 1, 'X0001', '2026-12-31', '2026-01-01')$$,
    '23514', 'ck_carteirinha_validade');

-- T13 | Regra: RF03 (número da carteirinha é único dentro do convênio)
-- Ação: cadastrar carteirinha com número já usado no mesmo convênio.
-- Esperado: ERRO 23505 em uq_carteirinha_numero.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_carteirinha_numero"
CALL pg_temp.espera_erro('T13',
    $$INSERT INTO carteirinha (id_paciente, id_convenio, numero, validade_inicio, validade_fim)
      SELECT 3, id_convenio, numero, '2030-01-01', '2030-12-31' FROM carteirinha WHERE id_carteirinha = 1$$,
    '23505', 'uq_carteirinha_numero');

-- T14 | Regra: RN09 (carteirinha válida na data) / R19 (validades do mesmo paciente
--       no mesmo convênio não se sobrepõem)
-- Ação: dar ao paciente 1 uma segunda carteirinha no mesmo convênio, com validade
--       que cruza a da carteirinha vigente (2023-2027).
-- Esperado: ERRO 23P01 em ex_carteirinha_validade.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_carteirinha_validade"
CALL pg_temp.espera_erro('T14',
    $$INSERT INTO carteirinha (id_paciente, id_convenio, numero, validade_inicio, validade_fim)
      SELECT 1, id_convenio, 'NOVA-0001', '2026-06-01', '2028-05-31' FROM carteirinha WHERE id_carteirinha = 1$$,
    '23P01', 'ex_carteirinha_validade');

-- T15 | Regra: RN09 (consulta por convênio usa uma carteirinha cadastrada)
-- Ação: registrar uma consulta particular como consulta por convênio, com carteirinha inexistente.
-- Esperado: ERRO 23503 em fk_consconv_carteirinha.
-- Mensagem do SGBD: ERROR:  insert or update on table "consulta_convenio" violates foreign key constraint "fk_consconv_carteirinha"
CALL pg_temp.espera_erro('T15',
    $$INSERT INTO consulta_convenio (id_consulta, id_carteirinha)
      SELECT min(id_consulta), 999999 FROM consulta c
      WHERE NOT EXISTS (SELECT 1 FROM consulta_convenio cc WHERE cc.id_consulta = c.id_consulta)$$,
    '23503', 'fk_consconv_carteirinha');

-- =====================================================================
-- RF04 - Médicos e consultórios
-- =====================================================================

-- T16 | Regra: RF04 (CRM + UF identificam o médico)
-- Ação: cadastrar médico com CRM e UF já usados pelo médico 10.
-- Esperado: ERRO 23505 em uq_medico_crm.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_medico_crm"
CALL pg_temp.espera_erro('T16',
    $$WITH u AS (
          INSERT INTO usuario (id_usuario, nome, login, senha_hash, email, perfil)
          VALUES (901, 'Médico Teste', 'med901', 'x', 'med901@clinica.exemplo.br', 'MEDICO')
          RETURNING id_usuario)
      INSERT INTO medico (id_usuario, crm, uf_crm, telefone)
      SELECT u.id_usuario, m.crm, m.uf_crm, '(32) 90000-0000' FROM u, medico m WHERE m.id_usuario = 10$$,
    '23505', 'uq_medico_crm');

-- T17 | Regra: RF04 (identificação do consultório é única)
-- Ação: cadastrar consultório com identificação já existente ('Sala 101').
-- Esperado: ERRO 23505 em uq_consultorio_identificacao.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_consultorio_identificacao"
CALL pg_temp.espera_erro('T17',
    $$INSERT INTO consultorio (identificacao, andar) VALUES ('Sala 101', 1)$$,
    '23505', 'uq_consultorio_identificacao');

-- T18 | Regra: RF04 (médico habilitado apenas em especialidades cadastradas)
-- Ação: associar o médico 10 a uma especialidade inexistente.
-- Esperado: ERRO 23503 em fk_medesp_especialidade.
-- Mensagem do SGBD: ERROR:  insert or update on table "medico_especialidade" violates foreign key constraint "fk_medesp_especialidade"
CALL pg_temp.espera_erro('T18',
    $$INSERT INTO medico_especialidade (id_medico, id_especialidade) VALUES (10, 999)$$,
    '23503', 'fk_medesp_especialidade');

-- =====================================================================
-- RF05 / RN02 - Escala de expediente
-- =====================================================================

-- T19 | Regra: RF05 (escala com hora de início e fim) / R14
-- Ação: cadastrar escala com hora de fim anterior à de início.
-- Esperado: ERRO 23514 em ck_escala_horario.
-- Mensagem do SGBD: ERROR:  new row for relation "escala_expediente" violates check constraint "ck_escala_horario"
CALL pg_temp.espera_erro('T19',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (10, 21, 6, '12:00', '08:00', 30, '2027-01-01')$$,
    '23514', 'ck_escala_horario');

-- T20 | Regra: RF05 (dia da semana da escala) / R13 (dia_semana entre 0 e 6)
-- Ação: cadastrar escala com dia da semana 7.
-- Esperado: ERRO 23514 em ck_escala_dia_semana.
-- Mensagem do SGBD: ERROR:  new row for relation "escala_expediente" violates check constraint "ck_escala_dia_semana"
CALL pg_temp.espera_erro('T20',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (10, 21, 7, '08:00', '12:00', 30, '2027-01-01')$$,
    '23514', 'ck_escala_dia_semana');

-- T21 | Regra: RF05 (duração de cada consulta) / R13 (duração positiva)
-- Ação: cadastrar escala com duração de consulta igual a zero.
-- Esperado: ERRO 23514 em ck_escala_duracao.
-- Mensagem do SGBD: ERROR:  new row for relation "escala_expediente" violates check constraint "ck_escala_duracao"
CALL pg_temp.espera_erro('T21',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (10, 21, 6, '08:00', '12:00', 0, '2027-01-01')$$,
    '23514', 'ck_escala_duracao');

-- T22 | Regra: RN02 (consultório não pode estar na escala de dois médicos ao mesmo tempo)
-- Ação: colocar o médico 30 (turno da tarde) no consultório 1 na segunda de manhã,
--       horário em que o consultório 1 já é do médico 10.
-- Esperado: ERRO 23P01 em ex_escala_consultorio.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_escala_consultorio"
CALL pg_temp.espera_erro('T22',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (30, 1, 1, '10:00', '12:00', 30, '2026-01-01')$$,
    '23P01', 'ex_escala_consultorio');

-- T23 | Regra: RN02 (médico não pode ter duas escalas sobrepostas)
-- Ação: dar ao médico 10 uma segunda escala na segunda de manhã, em outro consultório.
-- Esperado: ERRO 23P01 em ex_escala_medico.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_escala_medico"
CALL pg_temp.espera_erro('T23',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (10, 21, 1, '09:00', '11:00', 30, '2026-01-01')$$,
    '23P01', 'ex_escala_medico');

-- T24 | Regra: RN02 (escala sem sobreposição é aceita)
-- Ação: dar ao médico 10 uma escala no sábado de manhã no consultório 1 (livre).
-- Esperado: aceito.
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.espera_sucesso('T24',
    $$INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                                     duracao_consulta, vigencia_inicio)
      VALUES (10, 1, 6, '08:00', '12:00', 30, '2027-01-01')$$);

-- =====================================================================
-- RF06 - Bloqueios de agenda
-- =====================================================================

-- T25 | Regra: RF06 (tipos de bloqueio do médico) / R13
-- Ação: cadastrar bloqueio de médico com tipo inexistente.
-- Esperado: ERRO 23514 em ck_bloqmed_tipo.
-- Mensagem do SGBD: ERROR:  new row for relation "bloqueio_medico" violates check constraint "ck_bloqmed_tipo"
CALL pg_temp.espera_erro('T25',
    $$INSERT INTO bloqueio_medico (id_medico, tipo, inicio, fim, motivo)
      VALUES (10, 'VIAGEM', '2027-01-10', '2027-01-15', 'Teste')$$,
    '23514', 'ck_bloqmed_tipo');

-- T26 | Regra: RF06 (bloqueio com início e fim) / R14
-- Ação: cadastrar bloqueio de consultório que termina antes de começar.
-- Esperado: ERRO 23514 em ck_bloqcons_periodo.
-- Mensagem do SGBD: ERROR:  new row for relation "bloqueio_consultorio" violates check constraint "ck_bloqcons_periodo"
CALL pg_temp.espera_erro('T26',
    $$INSERT INTO bloqueio_consultorio (id_consultorio, id_administrador, tipo, inicio, fim, motivo)
      VALUES (1, 1, 'REFORMA', '2027-02-01', '2027-01-01', 'Teste')$$,
    '23514', 'ck_bloqcons_periodo');

-- T27 | Regra: RF06 e perfis da seção 1.2 (bloqueio de consultório é registrado por administrador)
-- Ação: registrar bloqueio de consultório em nome do usuário 4 (recepcionista).
-- Esperado: ERRO 23503 em fk_bloqcons_administrador.
-- Mensagem do SGBD: ERROR:  insert or update on table "bloqueio_consultorio" violates foreign key constraint "fk_bloqcons_administrador"
CALL pg_temp.espera_erro('T27',
    $$INSERT INTO bloqueio_consultorio (id_consultorio, id_administrador, tipo, inicio, fim, motivo)
      VALUES (1, 4, 'LIMPEZA', '2027-01-09 08:00', '2027-01-09 12:00', 'Teste')$$,
    '23503', 'fk_bloqcons_administrador');

-- =====================================================================
-- RF07 / RN03 / RN04 - Agendamento de consultas
-- =====================================================================

-- T28 | Regra: RF07 (agendamento de consulta válido é aceito)
-- Ação: agendar consulta do médico 10 no consultório 1, segunda 04/01/2027 às 08h
--       (dentro da escala e sem conflito).
-- Esperado: aceito.
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.espera_sucesso('T28',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      VALUES (5, 10, 1, 4, '2027-01-04 08:00', '2027-01-04 08:30', 'AGENDADA', '2026-11-20 10:00')$$);

-- T29 | Regra: RN03 (médico não pode ter duas consultas ativas sobrepostas)
-- Ação: agendar outra consulta para o mesmo médico e horário da consulta-base,
--       com outro paciente e outro consultório.
-- Esperado: ERRO 23P01 em ex_consulta_medico.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_consulta_medico"
CALL pg_temp.espera_erro('T29',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      SELECT CASE WHEN id_paciente = 20000 THEN 1 ELSE id_paciente + 1 END, id_medico, 21, 4,
             data_hora_inicio, data_hora_fim, 'AGENDADA', data_hora_agendamento
      FROM base$$,
    '23P01', 'ex_consulta_medico');

-- T30 | Regra: RN03 (consultório não pode ter duas consultas ativas sobrepostas)
-- Ação: agendar, no mesmo consultório e horário da consulta-base, uma consulta com
--       outro médico (o parceiro de consultório do turno da tarde, livre de manhã).
-- Esperado: ERRO 23P01 em ex_consulta_consultorio.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_consulta_consultorio"
CALL pg_temp.espera_erro('T30',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      SELECT CASE WHEN id_paciente = 20000 THEN 1 ELSE id_paciente + 1 END, id_medico + 20, id_consultorio, 4,
             data_hora_inicio, data_hora_fim, 'AGENDADA', data_hora_agendamento
      FROM base$$,
    '23P01', 'ex_consulta_consultorio');

-- T31 | Regra: RN04 (paciente não pode ter duas consultas ativas com o mesmo médico no mesmo dia)
-- Ação: agendar, para o paciente e o médico da consulta-base, outra consulta no mesmo
--       dia às 07h (sem sobreposição de horário), no consultório 21.
-- Esperado: ERRO 23P01 em ex_consulta_paciente_dia.
-- Mensagem do SGBD: ERROR:  conflicting key value violates exclusion constraint "ex_consulta_paciente_dia"
CALL pg_temp.espera_erro('T31',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      SELECT id_paciente, id_medico, 21, 4,
             data_hora_inicio::date + TIME '07:00', data_hora_inicio::date + TIME '07:30',
             'AGENDADA', data_hora_agendamento
      FROM base$$,
    '23P01', 'ex_consulta_paciente_dia');

-- T32 | Regra: RN03 (só consultas ATIVAS bloqueiam o horário)
-- Ação: cancelar a consulta-base e agendar outra consulta no mesmo horário e médico.
-- Esperado: aceito (consulta cancelada não ocupa o horário).
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.verifica('T32',
    ARRAY[$$UPDATE consulta SET status = 'CANCELADA', id_usuario_cancelamento = 4,
                                data_hora_cancelamento = data_hora_agendamento,
                                justificativa_cancelamento = 'Paciente desistiu'
            WHERE id_consulta = (SELECT id_consulta FROM base)$$,
          $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                                  data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
            SELECT CASE WHEN id_paciente = 20000 THEN 1 ELSE id_paciente + 1 END, id_medico, id_consultorio, 4,
                   data_hora_inicio, data_hora_fim, 'AGENDADA', data_hora_agendamento
            FROM base$$]);

-- T33 | Regra: RF07 (consulta de um paciente cadastrado)
-- Ação: agendar consulta para paciente inexistente.
-- Esperado: ERRO 23503 em fk_consulta_paciente.
-- Mensagem do SGBD: ERROR:  insert or update on table "consulta" violates foreign key constraint "fk_consulta_paciente"
CALL pg_temp.espera_erro('T33',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      VALUES (999999, 10, 1, 4, '2027-01-04 09:00', '2027-01-04 09:30', 'AGENDADA', '2026-11-20 10:00')$$,
    '23503', 'fk_consulta_paciente');

-- T34 | Regra: RF07 (consulta agendada por recepcionista)
-- Ação: agendar consulta registrando como responsável o usuário 10 (médico).
-- Esperado: ERRO 23503 em fk_consulta_recepcionista.
-- Mensagem do SGBD: ERROR:  insert or update on table "consulta" violates foreign key constraint "fk_consulta_recepcionista"
CALL pg_temp.espera_erro('T34',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      VALUES (5, 10, 1, 10, '2027-01-04 09:00', '2027-01-04 09:30', 'AGENDADA', '2026-11-20 10:00')$$,
    '23503', 'fk_consulta_recepcionista');

-- T35 | Regra: RF07 (horário da consulta) / R14
-- Ação: agendar consulta que termina antes de começar.
-- Esperado: ERRO 23514 em ck_consulta_horario.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_horario"
CALL pg_temp.espera_erro('T35',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      VALUES (5, 10, 1, 4, '2027-01-04 09:30', '2027-01-04 09:00', 'AGENDADA', '2026-11-20 10:00')$$,
    '23514', 'ck_consulta_horario');

-- =====================================================================
-- RF08 / RN06 - Confirmação, remarcação e cancelamento
-- =====================================================================

-- T36 | Regra: RF08 (ciclo de vida da consulta) / R13 (domínio do status)
-- Ação: alterar o status da consulta-base para um valor inexistente.
-- Esperado: ERRO 23514 em ck_consulta_status.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_status"
CALL pg_temp.espera_erro('T36',
    $$UPDATE consulta SET status = 'ADIADA' WHERE id_consulta = (SELECT id_consulta FROM base)$$,
    '23514', 'ck_consulta_status');

-- T37 | Regra: RN06 (cancelamento exige justificativa)
-- Ação: cancelar a consulta-base sem justificativa.
-- Esperado: ERRO 23514 em ck_consulta_cancelamento.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_cancelamento"
CALL pg_temp.espera_erro('T37',
    $$UPDATE consulta SET status = 'CANCELADA', id_usuario_cancelamento = 4,
                          data_hora_cancelamento = data_hora_agendamento
      WHERE id_consulta = (SELECT id_consulta FROM base)$$,
    '23514', 'ck_consulta_cancelamento');

-- T38 | Regra: RN06 (justificativa não pode ser vazia)
-- Ação: cancelar a consulta-base com justificativa só com espaços.
-- Esperado: ERRO 23514 em ck_consulta_cancelamento.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_cancelamento"
CALL pg_temp.espera_erro('T38',
    $$UPDATE consulta SET status = 'CANCELADA', id_usuario_cancelamento = 4,
                          data_hora_cancelamento = data_hora_agendamento,
                          justificativa_cancelamento = '   '
      WHERE id_consulta = (SELECT id_consulta FROM base)$$,
    '23514', 'ck_consulta_cancelamento');

-- T39 | Regra: RF08 (registro de quem cancelou) / R15 (dados de cancelamento só em consulta cancelada)
-- Ação: preencher dados de cancelamento em uma consulta que continua AGENDADA.
-- Esperado: ERRO 23514 em ck_consulta_cancelamento.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_cancelamento"
CALL pg_temp.espera_erro('T39',
    $$UPDATE consulta SET id_usuario_cancelamento = 4,
                          data_hora_cancelamento = data_hora_agendamento,
                          justificativa_cancelamento = 'Teste'
      WHERE id_consulta = (SELECT id_consulta FROM base)$$,
    '23514', 'ck_consulta_cancelamento');

-- T40 | Regra: RN06 / RF08 (cancelamento completo é aceito)
-- Ação: cancelar a consulta-base com usuário, data/hora e justificativa.
-- Esperado: aceito.
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.espera_sucesso('T40',
    $$UPDATE consulta SET status = 'CANCELADA', id_usuario_cancelamento = 4,
                          data_hora_cancelamento = data_hora_agendamento,
                          justificativa_cancelamento = 'Paciente solicitou por telefone'
      WHERE id_consulta = (SELECT id_consulta FROM base)$$);

-- T41 | Regra: RF08 (remarcação gera uma nova consulta vinculada à original;
--       cada consulta é remarcada no máximo uma vez)
-- Ação: criar uma segunda consulta apontando para uma original que já foi remarcada.
-- Esperado: ERRO 23505 em uq_consulta_original.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_consulta_original"
CALL pg_temp.espera_erro('T41',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista, id_consulta_original,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      SELECT id_paciente, id_medico, id_consultorio, 4, id_consulta_original,
             '2027-02-01 08:00', '2027-02-01 08:30', 'AGENDADA', '2026-11-20 10:00'
      FROM consulta
      WHERE id_consulta = (SELECT min(id_consulta) FROM consulta WHERE id_consulta_original IS NOT NULL)$$,
    '23505', 'uq_consulta_original');

-- T42 | Regra: RF07 (agendamento acontece antes da consulta)
-- Ação: registrar consulta com data de agendamento posterior ao início.
-- Esperado: ERRO 23514 em ck_consulta_agendamento.
-- Mensagem do SGBD: ERROR:  new row for relation "consulta" violates check constraint "ck_consulta_agendamento"
CALL pg_temp.espera_erro('T42',
    $$INSERT INTO consulta (id_paciente, id_medico, id_consultorio, id_recepcionista,
                            data_hora_inicio, data_hora_fim, status, data_hora_agendamento)
      VALUES (5, 10, 1, 4, '2027-01-04 09:00', '2027-01-04 09:30', 'AGENDADA', '2027-01-05 10:00')$$,
    '23514', 'ck_consulta_agendamento');

-- =====================================================================
-- RF09 / RN07 - Atendimento e receitas
-- =====================================================================

-- T43 | Regra: RN07 / RF09 (uma consulta gera no máximo um atendimento)
-- Ação: registrar um segundo atendimento para uma consulta que já tem atendimento.
-- Esperado: ERRO 23505 em uq_atendimento_consulta.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "uq_atendimento_consulta"
CALL pg_temp.espera_erro('T43',
    $$INSERT INTO atendimento (id_consulta, data_hora, sintomas, diagnostico)
      SELECT id_consulta, data_hora, 'Teste', 'Teste' FROM atendimento WHERE id_atendimento = 1$$,
    '23505', 'uq_atendimento_consulta');

-- T44 | Regra: RF09 (atendimento registra sintomas e diagnóstico)
-- Ação: registrar atendimento com diagnóstico vazio.
-- Esperado: ERRO 23514 em ck_atendimento_diagnostico.
-- Mensagem do SGBD: ERROR:  new row for relation "atendimento" violates check constraint "ck_atendimento_diagnostico"
CALL pg_temp.espera_erro('T44',
    $$INSERT INTO atendimento (id_consulta, data_hora, sintomas, diagnostico)
      SELECT id_consulta, data_hora_inicio, 'Dor de cabeça', '' FROM base$$,
    '23514', 'ck_atendimento_diagnostico');

-- T45 | Regra: RF09 (cada medicamento é um item numerado da receita)
-- Ação: inserir item de receita com número 0.
-- Esperado: ERRO 23514 em ck_itemrec_num.
-- Mensagem do SGBD: ERROR:  new row for relation "item_receita" violates check constraint "ck_itemrec_num"
CALL pg_temp.espera_erro('T45',
    $$INSERT INTO item_receita (id_receita, num_item, medicamento, posologia, duracao)
      VALUES (1, 0, 'Dipirona 500 mg', '1 comprimido de 8 em 8 horas', '5 dias')$$,
    '23514', 'ck_itemrec_num');

-- T46 | Regra: RF09 (item identificado pela receita e pelo número do item)
-- Ação: inserir um segundo item 1 na receita 1.
-- Esperado: ERRO 23505 em pk_item_receita.
-- Mensagem do SGBD: ERROR:  duplicate key value violates unique constraint "pk_item_receita"
CALL pg_temp.espera_erro('T46',
    $$INSERT INTO item_receita (id_receita, num_item, medicamento, posologia, duracao)
      VALUES (1, 1, 'Dipirona 500 mg', '1 comprimido de 8 em 8 horas', '5 dias')$$,
    '23505', 'pk_item_receita');

-- T47 | Regra: RF09 (itens existem apenas dentro da receita) - ação ON DELETE CASCADE
-- Ação: excluir a receita 1.
-- Esperado: aceito; os itens da receita 1 são removidos junto (contagem = 0).
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.verifica('T47',
    ARRAY[$$DELETE FROM receita WHERE id_receita = 1$$],
    $$SELECT count(*) FROM item_receita WHERE id_receita = 1$$, 0);

-- T48 | Regra: RF10 (prontuário preservado) - ação ON DELETE RESTRICT
-- Ação: excluir um atendimento que tem receita.
-- Esperado: ERRO 23503 ou 23001 em fk_receita_atendimento.
-- Mensagem do SGBD: ERROR:  update or delete on table "atendimento" violates foreign key constraint "fk_receita_atendimento" on table "receita"
CALL pg_temp.espera_erro('T48',
    $$DELETE FROM atendimento WHERE id_atendimento = (SELECT id_atendimento FROM receita WHERE id_receita = 1)$$,
    '23503', 'fk_receita_atendimento', '23001');

-- =====================================================================
-- RF10 / RN10 - Exames e resultados
-- =====================================================================

-- T49 | Regra: RN10 (data de realização não pode ser anterior à solicitação)
-- Ação: registrar resultado de exame com realização antes da solicitação.
-- Esperado: ERRO 23514 em ck_exame_realizacao.
-- Mensagem do SGBD: ERROR:  new row for relation "exame_solicitado" violates check constraint "ck_exame_realizacao"
CALL pg_temp.espera_erro('T49',
    $$UPDATE exame_solicitado
      SET data_realizacao = data_solicitacao - 3, resultado = 'Normal',
          data_registro_resultado = data_solicitacao + 1 + TIME '10:00'
      WHERE id_exame = (SELECT min(id_exame) FROM exame_solicitado WHERE resultado IS NULL)$$,
    '23514', 'ck_exame_realizacao');

-- T50 | Regra: RN10 / RF10 (resultado registrado junto com a data de realização)
-- Ação: registrar resultado sem data de realização.
-- Esperado: ERRO 23514 em ck_exame_resultado.
-- Mensagem do SGBD: ERROR:  new row for relation "exame_solicitado" violates check constraint "ck_exame_resultado"
CALL pg_temp.espera_erro('T50',
    $$UPDATE exame_solicitado
      SET resultado = 'Normal', data_registro_resultado = data_solicitacao + 1 + TIME '10:00'
      WHERE id_exame = (SELECT min(id_exame) FROM exame_solicitado WHERE resultado IS NULL)$$,
    '23514', 'ck_exame_resultado');

-- T51 | Regra: RN10 (resultado só para exame solicitado em um atendimento)
-- Ação: solicitar exame vinculado a atendimento inexistente.
-- Esperado: ERRO 23503 em fk_exame_atendimento.
-- Mensagem do SGBD: ERROR:  insert or update on table "exame_solicitado" violates foreign key constraint "fk_exame_atendimento"
CALL pg_temp.espera_erro('T51',
    $$INSERT INTO exame_solicitado (id_atendimento, id_tipo_exame, data_solicitacao, indicacao_clinica)
      VALUES (999999, 1, '2026-11-20', 'Teste')$$,
    '23503', 'fk_exame_atendimento');

-- T52 | Regra: RN10 / RF10 (registro de resultado válido é aceito)
-- Ação: registrar resultado com realização 2 dias após a solicitação.
-- Esperado: aceito.
-- Mensagem do SGBD: nenhuma (comando aceito).
CALL pg_temp.espera_sucesso('T52',
    $$UPDATE exame_solicitado
      SET data_realizacao = data_solicitacao + 2, resultado = 'Dentro dos valores de referência',
          data_registro_resultado = data_solicitacao + 3 + TIME '10:00'
      WHERE id_exame = (SELECT min(id_exame) FROM exame_solicitado WHERE resultado IS NULL)$$);

-- =====================================================================
-- Regras da seção 3 que NÃO são verificadas por este script
-- ---------------------------------------------------------------------
-- RN01 (consulta dentro da escala e fora dos bloqueios), RN05 (máximo de
-- 15 consultas ativas por dia), RN06 na parte do prazo de 1 hora, RN07 na
-- parte "só para consulta confirmada", RN08 (menor com responsável) e
-- RN09 na parte de titularidade e validade da carteirinha dependem de
-- dados de outras linhas ou tabelas, ou da data atual. Não podem ser
-- escritas como PK, FK, UNIQUE, CHECK ou EXCLUDE e são tratadas por
-- gatilho ou pela aplicação (ver seção 5). Os dados carregados pelo
-- 02_carga.sql respeitam essas regras.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Resumo
-- ---------------------------------------------------------------------
SELECT situacao, count(*) AS testes FROM resultado_teste GROUP BY situacao ORDER BY situacao DESC;

SELECT teste, detalhe AS motivo_da_falha FROM resultado_teste WHERE situacao = 'FALHOU' ORDER BY teste;
