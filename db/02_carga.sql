-- =====================================================================
-- Todos os dados são fictícios e gerados por script (generate_series).
-- A geração é determinística: a "aleatoriedade" vem de um hash (md5) de
-- chaves fixas, então toda execução produz exatamente os mesmos dados.
--
-- Data de referência do conjunto ("hoje" para os dados): 20/11/2026.
-- Consultas antes dela estão REALIZADA, CANCELADA, FALTOU ou REMARCADA;
-- a partir dela, AGENDADA, CONFIRMADA ou CANCELADA.
--
-- Volumes aproximados:
--   consulta ~ 247 mil linhas (tabela principal dos experimentos da seção 8)
--   atendimento ~ 190 mil, item_receita ~ 152 mil, exame_solicitado ~ 57 mil
--
-- Os dados respeitam as regras de negócio, inclusive as que não são
-- declarativas: consultas só dentro da escala do médico (RN01), fora dos
-- bloqueios (RN01), sem sobreposição (RN03/RN04), no máximo 10 por dia
-- por médico (RN05), menores sempre com responsável (RN08), carteirinha do
-- próprio paciente e válida na data (RN09). Cada CEP é cadastrado uma vez
-- na tabela cep, com sua cidade e UF (seção 6.4).
-- =====================================================================

SET client_min_messages = warning;

BEGIN;

-- ---------------------------------------------------------------------
-- Funções auxiliares (temporárias, somem ao fim da sessão)
-- ---------------------------------------------------------------------

-- Número pseudoaleatório determinístico em [0, 1) a partir de um texto.
CREATE FUNCTION pg_temp.rnd(chave TEXT) RETURNS DOUBLE PRECISION
LANGUAGE sql IMMUTABLE AS $$
    SELECT ('x' || substr(md5(chave), 1, 8))::bit(32)::bigint / 4294967296.0
$$;

-- Escolhe um elemento de um vetor a partir de um inteiro.
CREATE FUNCTION pg_temp.pick(v TEXT[], i BIGINT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT v[1 + (abs(i) % array_length(v, 1))]
$$;

-- Nome completo fictício a partir de um inteiro.
CREATE FUNCTION pg_temp.nome_pessoa(i BIGINT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT pg_temp.pick(ARRAY['Ana','Bruno','Carla','Daniel','Eduarda','Felipe','Gabriela',
             'Henrique','Isabela','João','Karina','Lucas','Mariana','Nicolas','Olívia','Pedro',
             'Rafaela','Samuel','Tatiane','Vinícius','Yasmin','André','Beatriz','Caio','Débora',
             'Emanuel','Fernanda','Gustavo','Helena','Igor','Júlia','Leonardo'], i)
        || ' ' ||
           pg_temp.pick(ARRAY['Silva','Santos','Oliveira','Souza','Rodrigues','Ferreira','Alves',
             'Pereira','Lima','Gomes','Costa','Ribeiro','Martins','Carvalho','Almeida','Lopes',
             'Soares','Fernandes','Vieira','Barbosa','Rocha','Dias','Nascimento','Andrade',
             'Moreira','Nunes','Marques','Machado','Mendes','Freitas','Cardoso','Teixeira'], i / 32)
        || ' ' ||
           pg_temp.pick(ARRAY['Araújo','Campos','Duarte','Fonseca','Guimarães','Lacerda','Moura',
             'Pacheco','Queiroz','Rezende','Siqueira','Tavares','Valente','Xavier','Brandão',
             'Coelho','Dornelas','Faria','Leal','Neves','Pinto','Ramos','Sales','Viana'], i / 1024)
$$;

-- ---------------------------------------------------------------------
-- Usuários: 3 administradores, 6 recepcionistas, 40 médicos
-- ids fixos: administradores 1-3, recepcionistas 4-9, médicos 10-49
-- ---------------------------------------------------------------------
INSERT INTO usuario (id_usuario, nome, login, senha_hash, email, perfil, ativo)
SELECT i,
       pg_temp.nome_pessoa(i * 7 + 3),
       CASE WHEN i <= 3 THEN 'admin' || i
            WHEN i <= 9 THEN 'recep' || (i - 3)
            ELSE 'med' || (i - 9) END,
       md5('senha-' || i),
       CASE WHEN i <= 3 THEN 'admin' || i
            WHEN i <= 9 THEN 'recep' || (i - 3)
            ELSE 'med' || (i - 9) END || '@clinica.exemplo.br',
       CASE WHEN i <= 3 THEN 'ADMINISTRADOR'
            WHEN i <= 9 THEN 'RECEPCIONISTA'
            ELSE 'MEDICO' END,
       TRUE
FROM generate_series(1, 49) AS i;

INSERT INTO administrador (id_usuario) SELECT i FROM generate_series(1, 3) AS i;
INSERT INTO recepcionista (id_usuario) SELECT i FROM generate_series(4, 9) AS i;

INSERT INTO medico (id_usuario, crm, uf_crm, telefone)
SELECT 9 + m,
       (52000 + m * 37)::text,
       CASE WHEN m % 8 = 0 THEN 'RJ' WHEN m % 11 = 0 THEN 'SP' ELSE 'MG' END,
       '(32) 9' || lpad((8800 + m)::text, 4, '0') || '-' || lpad((m * 113 % 10000)::text, 4, '0')
FROM generate_series(1, 40) AS m;

-- ---------------------------------------------------------------------
-- Especialidades e habilitação dos médicos
-- ---------------------------------------------------------------------
INSERT INTO especialidade (id_especialidade, nome) VALUES
    (1, 'Clínica Médica'), (2, 'Cardiologia'), (3, 'Pediatria'), (4, 'Dermatologia'),
    (5, 'Ortopedia'), (6, 'Ginecologia'), (7, 'Neurologia'), (8, 'Oftalmologia'),
    (9, 'Psiquiatria'), (10, 'Endocrinologia');

-- especialidade principal: 4 médicos por especialidade
INSERT INTO medico_especialidade (id_medico, id_especialidade)
SELECT 9 + m, ((m - 1) % 10) + 1 FROM generate_series(1, 40) AS m;

-- segunda especialidade para os médicos com m múltiplo de 3
INSERT INTO medico_especialidade (id_medico, id_especialidade)
SELECT 9 + m, ((m + 4) % 10) + 1
FROM generate_series(1, 40) AS m
WHERE m % 3 = 0 AND ((m + 4) % 10) + 1 <> ((m - 1) % 10) + 1;

-- ---------------------------------------------------------------------
-- Consultórios: 20 ativos (4 andares x 5 salas) e 2 inativos
-- ---------------------------------------------------------------------
INSERT INTO consultorio (id_consultorio, identificacao, andar, ativo)
SELECT k, 'Sala ' || (((k - 1) / 5 + 1) * 100 + ((k - 1) % 5) + 1), ((k - 1) / 5 + 1)::smallint, TRUE
FROM generate_series(1, 20) AS k;

INSERT INTO consultorio (id_consultorio, identificacao, andar, ativo) VALUES
    (21, 'Sala 501', 5, FALSE),
    (22, 'Sala 502', 5, FALSE);

-- ---------------------------------------------------------------------
-- Escalas: médicos 1-20 de manhã (08h-13h) e 21-40 à tarde (13h-18h),
-- consultas de 30 min. Os médicos 31–40 só atendem de terça a quinta.
-- O médico m da manhã e o
-- médico m+20 da tarde dividem o mesmo consultório (RN02).
-- ---------------------------------------------------------------------
INSERT INTO escala_expediente (id_medico, id_consultorio, dia_semana, hora_inicio, hora_fim,
                               duracao_consulta, vigencia_inicio, vigencia_fim)
SELECT 9 + m,
       ((m - 1) % 20) + 1,
       dia,
       CASE WHEN m <= 20 THEN TIME '08:00' ELSE TIME '13:00' END,
       CASE WHEN m <= 20 THEN TIME '13:00' ELSE TIME '18:00' END,
       30,
       DATE '2024-01-01',
       NULL
FROM generate_series(1, 40) AS m
CROSS JOIN generate_series(1, 5) AS dia
WHERE NOT (m > 30 AND dia IN (1, 5));

-- ---------------------------------------------------------------------
-- Bloqueios de agenda dos médicos
-- ---------------------------------------------------------------------
-- férias: 10 dias por ano, em datas diferentes para cada médico
INSERT INTO bloqueio_medico (id_medico, tipo, inicio, fim, motivo)
SELECT 9 + m, 'FERIAS',
       make_date(a, 1, 1) + ((m * 37 + a) % 330),
       make_date(a, 1, 1) + ((m * 37 + a) % 330) + 10,
       'Férias anuais'
FROM generate_series(1, 40) AS m
CROSS JOIN generate_series(2024, 2026) AS a;

-- congresso: 2 dias em 2025 para os médicos pares
INSERT INTO bloqueio_medico (id_medico, tipo, inicio, fim, motivo)
SELECT 9 + m, 'CONGRESSO',
       DATE '2025-09-15' + (m % 4) * 7,
       DATE '2025-09-15' + (m % 4) * 7 + 2,
       'Congresso da especialidade'
FROM generate_series(2, 40, 2) AS m;

-- folgas na semana do Natal de 2026 para os médicos múltiplos de 5
INSERT INTO bloqueio_medico (id_medico, tipo, inicio, fim, motivo)
SELECT 9 + m, 'FOLGA', TIMESTAMP '2026-12-21 00:00', TIMESTAMP '2026-12-25 00:00', 'Folga de fim de ano'
FROM generate_series(5, 40, 5) AS m;

-- ausência pontual (meio período) para alguns médicos
INSERT INTO bloqueio_medico (id_medico, tipo, inicio, fim, motivo)
SELECT 9 + m, 'AUSENCIA',
       DATE '2026-03-02' + m * 3 + CASE WHEN m <= 20 THEN TIME '08:00' ELSE TIME '13:00' END,
       DATE '2026-03-02' + m * 3 + CASE WHEN m <= 20 THEN TIME '13:00' ELSE TIME '18:00' END,
       'Compromisso pessoal'
FROM generate_series(1, 40, 3) AS m;

-- ---------------------------------------------------------------------
-- Bloqueios de consultório: limpeza terminal aos sábados (não há
-- expediente) e uma reforma em consultório inativo
-- ---------------------------------------------------------------------
INSERT INTO bloqueio_consultorio (id_consultorio, id_administrador, tipo, inicio, fim, motivo)
SELECT k, 1 + (k % 3), 'LIMPEZA',
       sab + TIME '08:00', sab + TIME '12:00', 'Limpeza terminal mensal'
FROM generate_series(1, 20) AS k
CROSS JOIN LATERAL (
    SELECT d::date AS sab
    FROM generate_series(DATE '2024-01-06', DATE '2026-12-26', INTERVAL '28 days') AS d
) AS s;

INSERT INTO bloqueio_consultorio (id_consultorio, id_administrador, tipo, inicio, fim, motivo) VALUES
    (21, 1, 'REFORMA', TIMESTAMP '2026-10-01 00:00', TIMESTAMP '2027-02-01 00:00', 'Reforma do 5º andar'),
    (7,  2, 'MANUTENCAO', TIMESTAMP '2025-07-12 07:00', TIMESTAMP '2025-07-12 18:00', 'Troca do ar-condicionado');

-- ---------------------------------------------------------------------
-- Pacientes: 20 000 (1 em cada 7 é menor de idade)
-- ---------------------------------------------------------------------
-- CEPs usados pelos pacientes (cidade e UF gravadas uma vez por CEP)
INSERT INTO cep (cep, cidade, uf)
SELECT DISTINCT
       CASE WHEN p % 20 = 0 THEN '36120000' ELSE '360' || lpad((p % 99999)::text, 5, '0') END,
       CASE WHEN p % 20 = 0 THEN 'Matias Barbosa' ELSE 'Juiz de Fora' END,
       'MG'
FROM generate_series(1, 20000) AS p;

INSERT INTO paciente (id_paciente, cpf, nome, data_nascimento, telefone, email,
                      logradouro, numero, complemento, bairro, cep)
SELECT p,
       '1' || lpad(p::text, 10, '0'),
       pg_temp.nome_pessoa(p * 31 + 17),
       CASE WHEN p % 7 = 0
            THEN DATE '2008-01-01' + (p * 13 % 5110)          -- nascidos de 2008 a 2021
            ELSE DATE '1940-01-01' + (p * 17 % 23740) END,   -- nascidos de 1940 a 2004
       '(32) 9' || lpad((p % 10000)::text, 4, '0') || '-' || lpad((p * 7 % 10000)::text, 4, '0'),
       CASE WHEN p % 4 = 0 THEN NULL ELSE 'paciente' || p || '@email.exemplo.br' END,
       pg_temp.pick(ARRAY['Rua Halfeld','Av. Barão do Rio Branco','Rua São João','Av. Rio Branco',
                          'Rua Santo Antônio','Rua Batista de Oliveira','Av. Getúlio Vargas',
                          'Rua Marechal Deodoro','Rua Espírito Santo','Av. dos Andradas'], p),
       ((p * 11) % 2000 + 1)::text,
       CASE WHEN p % 3 = 0 THEN 'Apto ' || ((p % 12) + 1) * 100 + 1 ELSE NULL END,
       pg_temp.pick(ARRAY['Centro','São Mateus','Cascatinha','Granbery','Bom Pastor',
                          'Alto dos Passos','Santa Helena','Benfica','Manoel Honório'], p / 10),
       CASE WHEN p % 20 = 0 THEN '36120000' ELSE '360' || lpad((p % 99999)::text, 5, '0') END
FROM generate_series(1, 20000) AS p;

-- ---------------------------------------------------------------------
-- Responsáveis legais: um para cada dois menores (irmãos), e um segundo
-- responsável para parte deles. Alguns responsáveis também são pacientes
-- adultos da clínica (mesmo CPF e nome).
-- ---------------------------------------------------------------------
CREATE TEMP TABLE menor AS
SELECT id_paciente, row_number() OVER (ORDER BY id_paciente) AS k
FROM paciente WHERE id_paciente % 7 = 0;

INSERT INTO responsavel_legal (id_responsavel, cpf, nome, telefone)
SELECT r,
       CASE WHEN r % 10 = 0
            THEN (SELECT cpf FROM paciente WHERE id_paciente = r * 5 + 1)   -- também é paciente
            ELSE '2' || lpad(r::text, 10, '0') END,
       CASE WHEN r % 10 = 0
            THEN (SELECT nome FROM paciente WHERE id_paciente = r * 5 + 1)
            ELSE pg_temp.nome_pessoa(r * 53 + 5) END,
       '(32) 8' || lpad((r % 10000)::text, 4, '0') || '-' || lpad((r * 3 % 10000)::text, 4, '0')
FROM generate_series(1, (SELECT (count(*) + 1) / 2 FROM menor)::int) AS r;

INSERT INTO paciente_responsavel (id_paciente, id_responsavel, parentesco)
SELECT m.id_paciente, (m.k + 1) / 2,
       pg_temp.pick(ARRAY['Mãe', 'Pai', 'Avó', 'Avô', 'Tia', 'Tutor legal'], m.k / 2)
FROM menor m;

-- segundo responsável (o responsável da "família" seguinte) para 1 em cada 4 menores
INSERT INTO paciente_responsavel (id_paciente, id_responsavel, parentesco)
SELECT m.id_paciente, (m.k + 1) / 2 + 1, 'Pai'
FROM menor m
WHERE m.k % 4 = 0 AND (m.k + 1) / 2 + 1 <= (SELECT max(id_responsavel) FROM responsavel_legal);

-- ---------------------------------------------------------------------
-- Convênios e carteirinhas (60% dos pacientes têm convênio)
-- ---------------------------------------------------------------------
INSERT INTO convenio (id_convenio, nome, registro_ans, ativo) VALUES
    (1, 'Vida Plena Saúde', '410001', TRUE),
    (2, 'Mantiqueira Assistência Médica', '410002', TRUE),
    (3, 'Bem Cuidar Planos', '410003', TRUE),
    (4, 'Saúde Integral Mineira', '410004', TRUE),
    (5, 'Cooperativa Médica Zona da Mata', '410005', TRUE),
    (6, 'Amparo Saúde', '410006', TRUE),
    (7, 'Planus Saúde (descredenciado)', '410007', FALSE);

-- carteirinha vigente (2023 a 2027)
INSERT INTO carteirinha (id_carteirinha, id_paciente, id_convenio, numero, validade_inicio, validade_fim)
SELECT p, p, ((p * 3) % 6) + 1, lpad(p::text, 12, '0'), DATE '2023-01-01', DATE '2027-12-31'
FROM generate_series(1, 20000) AS p
WHERE p % 5 IN (0, 1, 2);

-- carteirinha antiga, já vencida, no mesmo convênio (1 em cada 25 pacientes)
INSERT INTO carteirinha (id_carteirinha, id_paciente, id_convenio, numero, validade_inicio, validade_fim)
SELECT 20000 + p, p, ((p * 3) % 6) + 1, 'A' || lpad(p::text, 11, '0'), DATE '2020-01-01', DATE '2022-12-31'
FROM generate_series(1, 20000) AS p
WHERE p % 25 = 0;

-- ---------------------------------------------------------------------
-- Consultas (~247 mil)
-- Cada médico tem 10 horários de 30 min por dia de expediente. Um horário
-- é ocupado com 90% de chance, e nunca em dia de bloqueio do médico.
-- O paciente do horário é calculado de forma que o mesmo paciente nunca
-- aparece duas vezes com o mesmo médico no mesmo dia (RN04).
-- ---------------------------------------------------------------------
CREATE TEMP TABLE horario AS
WITH dias AS (
    SELECT d::date AS dia, (d::date - DATE '2024-01-01') AS idx
    FROM generate_series(DATE '2024-01-01', DATE '2026-12-31', INTERVAL '1 day') AS d
    WHERE extract(isodow FROM d) BETWEEN 1 AND 5
),
base AS (
    SELECT m, d.dia, d.idx, s,
           d.dia + CASE WHEN m <= 20 THEN TIME '08:00' ELSE TIME '13:00' END
                 + s * INTERVAL '30 minutes' AS inicio
    FROM generate_series(1, 40) AS m
    CROSS JOIN dias d
    CROSS JOIN generate_series(0, 9) AS s
    WHERE pg_temp.rnd('slot-' || m || '-' || d.idx || '-' || s) < 0.90
)
SELECT b.m, b.dia, b.idx, b.s, b.inicio,
       b.inicio + INTERVAL '30 minutes' AS fim,
       ((b.m * 7919 + b.idx * 104729 + b.s * 13) % 20000) + 1 AS id_paciente,
       pg_temp.rnd('status-' || b.m || '-' || b.idx || '-' || b.s) AS r
FROM base b
JOIN escala_expediente ee
    ON ee.id_medico = 9 + b.m
   AND ee.id_consultorio = ((b.m - 1) % 20) + 1
   AND ee.dia_semana = extract(isodow FROM b.dia)
   AND b.dia >= ee.vigencia_inicio
   AND (ee.vigencia_fim IS NULL OR b.dia <= ee.vigencia_fim)
   AND b.inicio::time >= ee.hora_inicio
   AND (b.inicio + INTERVAL '30 minutes')::time <= ee.hora_fim
WHERE NOT EXISTS (
    SELECT 1 FROM bloqueio_medico bm
    WHERE bm.id_medico = 9 + b.m
      AND b.inicio < bm.fim
      AND b.inicio + INTERVAL '30 minutes' > bm.inicio
);

ALTER TABLE horario ADD COLUMN id_consulta INTEGER;
ALTER TABLE horario ADD COLUMN status VARCHAR(12);

-- id em ordem cronológica
UPDATE horario h SET id_consulta = o.rn
FROM (SELECT m, idx, s, row_number() OVER (ORDER BY inicio, m) AS rn FROM horario) o
WHERE h.m = o.m AND h.idx = o.idx AND h.s = o.s;

UPDATE horario SET status = CASE
    WHEN inicio < TIMESTAMP '2026-11-20 00:00' THEN
        CASE WHEN r < 0.80 THEN 'REALIZADA'
             WHEN r < 0.90 THEN 'CANCELADA'
             WHEN r < 0.97 THEN 'FALTOU'
             ELSE 'REMARCADA' END
    ELSE
        CASE WHEN r < 0.70 THEN 'AGENDADA'
             WHEN r < 0.90 THEN 'CONFIRMADA'
             ELSE 'CANCELADA' END
END;

CREATE UNIQUE INDEX ON horario (m, idx, s);

-- Remarcação: a nova consulta é o mesmo horário do mesmo médico uma semana
-- depois, para o mesmo paciente (R17). Se esse horário não existe ou também
-- foi remarcado, a consulta original vira FALTOU.
CREATE TEMP TABLE remarcacao AS
SELECT o.id_consulta AS id_original, n.id_consulta AS id_nova, o.id_paciente
FROM horario o
JOIN horario n ON n.m = o.m AND n.idx = o.idx + 7 AND n.s = o.s
WHERE o.status = 'REMARCADA'
  AND n.status <> 'REMARCADA';   -- sem remarcação em cadeia

UPDATE horario SET status = 'FALTOU'
WHERE status = 'REMARCADA'
  AND id_consulta NOT IN (SELECT id_original FROM remarcacao);

INSERT INTO consulta (id_consulta, id_paciente, id_medico, id_consultorio, id_recepcionista,
                      id_consulta_original, data_hora_inicio, data_hora_fim, status,
                      data_hora_agendamento, observacao, id_usuario_cancelamento,
                      data_hora_cancelamento, justificativa_cancelamento)
SELECT h.id_consulta,
       COALESCE(rm.id_paciente, h.id_paciente),
       9 + h.m,
       ((h.m - 1) % 20) + 1,
       4 + (h.id_consulta % 6),
       rm.id_original,
       h.inicio,
       h.fim,
       h.status,
       h.inicio - ((h.id_consulta % 30) + 1) * INTERVAL '1 day' - (h.id_consulta % 8) * INTERVAL '1 hour',
       CASE WHEN h.id_consulta % 9 = 0 THEN 'Primeira consulta'
            WHEN h.id_consulta % 13 = 0 THEN 'Retorno' ELSE NULL END,
       CASE WHEN h.status = 'CANCELADA'
            THEN CASE WHEN h.id_consulta % 10 = 0 THEN 1 ELSE 4 + (h.id_consulta % 6) END END,
       CASE WHEN h.status = 'CANCELADA'
            THEN h.inicio - ((h.id_consulta % 30) + 1) * INTERVAL '12 hours' END,
       CASE WHEN h.status = 'CANCELADA'
            THEN pg_temp.pick(ARRAY['Paciente solicitou cancelamento por telefone',
                                    'Paciente com imprevisto no trabalho',
                                    'Paciente internado em outro hospital',
                                    'Médico precisou se ausentar',
                                    'Paciente não conseguiu transporte'], h.id_consulta) END
FROM horario h
LEFT JOIN remarcacao rm ON rm.id_nova = h.id_consulta
ORDER BY h.id_consulta;

-- Consultas por convênio: 85% das consultas de pacientes com carteirinha
-- vigente usam a carteirinha (do próprio paciente e válida na data: RN09)
INSERT INTO consulta_convenio (id_consulta, id_carteirinha)
SELECT c.id_consulta, ca.id_carteirinha
FROM consulta c
JOIN carteirinha ca ON ca.id_paciente = c.id_paciente
                   AND c.data_hora_inicio::date BETWEEN ca.validade_inicio AND ca.validade_fim
WHERE pg_temp.rnd('conv-' || c.id_consulta) < 0.85;

-- ---------------------------------------------------------------------
-- Atendimentos: um para cada consulta REALIZADA (RN07)
-- ---------------------------------------------------------------------
INSERT INTO atendimento (id_atendimento, id_consulta, data_hora, sintomas, diagnostico, observacoes)
SELECT row_number() OVER (ORDER BY c.id_consulta),
       c.id_consulta,
       c.data_hora_inicio + INTERVAL '5 minutes',
       pg_temp.pick(ARRAY['Dor de cabeça recorrente', 'Febre e tosse há 3 dias',
                          'Dor lombar ao levantar peso', 'Cansaço e falta de ar aos esforços',
                          'Manchas avermelhadas na pele', 'Dor no joelho direito',
                          'Retorno para avaliação de exames', 'Insônia e ansiedade',
                          'Visão embaçada para perto', 'Palpitações ocasionais'], c.id_consulta),
       pg_temp.pick(ARRAY['Cefaleia tensional', 'Infecção de vias aéreas superiores',
                          'Lombalgia mecânica', 'Hipertensão arterial sistêmica',
                          'Dermatite de contato', 'Condromalácia patelar',
                          'Quadro estável, manter conduta', 'Transtorno de ansiedade',
                          'Presbiopia', 'Arritmia benigna em investigação'], c.id_consulta),
       CASE WHEN c.id_consulta % 6 = 0 THEN 'Orientado retorno em 30 dias' END
FROM consulta c
WHERE c.status = 'REALIZADA';

-- ---------------------------------------------------------------------
-- Receitas (40% dos atendimentos) com 1 a 3 itens
-- ---------------------------------------------------------------------
INSERT INTO receita (id_receita, id_atendimento, data_emissao, observacoes)
SELECT row_number() OVER (ORDER BY a.id_atendimento),
       a.id_atendimento,
       a.data_hora::date,
       CASE WHEN a.id_atendimento % 7 = 0 THEN 'Uso contínuo' END
FROM atendimento a
WHERE a.id_atendimento % 5 IN (0, 1);

INSERT INTO item_receita (id_receita, num_item, medicamento, posologia, duracao)
SELECT r.id_receita, n,
       pg_temp.pick(ARRAY['Dipirona 500 mg', 'Amoxicilina 500 mg', 'Losartana 50 mg',
                          'Ibuprofeno 600 mg', 'Omeprazol 20 mg', 'Loratadina 10 mg',
                          'Sertralina 50 mg', 'Metformina 850 mg', 'Paracetamol 750 mg',
                          'Prednisona 20 mg'], r.id_receita * 3 + n),
       pg_temp.pick(ARRAY['1 comprimido de 8 em 8 horas', '1 comprimido de 12 em 12 horas',
                          '1 comprimido ao dia, em jejum', '1 comprimido à noite',
                          '1 comprimido se dor ou febre'], r.id_receita + n),
       pg_temp.pick(ARRAY['5 dias', '7 dias', '10 dias', '30 dias', 'Uso contínuo'], r.id_receita * 7 + n)
FROM receita r
CROSS JOIN LATERAL generate_series(1, (r.id_receita % 3) + 1) AS n;

-- ---------------------------------------------------------------------
-- Tipos de exame e exames solicitados (30% dos atendimentos)
-- Os tipos 14 e 15 nunca são solicitados.
-- ---------------------------------------------------------------------
INSERT INTO tipo_exame (id_tipo_exame, nome, preparo) VALUES
    (1, 'Hemograma completo', 'Jejum de 4 horas'),
    (2, 'Glicemia em jejum', 'Jejum de 8 a 12 horas'),
    (3, 'Colesterol total e frações', 'Jejum de 12 horas'),
    (4, 'TSH e T4 livre', NULL),
    (5, 'Urina tipo I', 'Primeira urina da manhã'),
    (6, 'Eletrocardiograma', NULL),
    (7, 'Raio-X de tórax', NULL),
    (8, 'Ultrassonografia abdominal', 'Jejum de 8 horas'),
    (9, 'Ecocardiograma', NULL),
    (10, 'Raio-X de joelho', NULL),
    (11, 'Hemoglobina glicada', NULL),
    (12, 'Creatinina e ureia', 'Jejum de 4 horas'),
    (13, 'Teste ergométrico', 'Roupa leve e tênis'),
    (14, 'Ressonância magnética de crânio', 'Retirar objetos metálicos'),
    (15, 'Densitometria óssea', 'Não usar suplemento de cálcio 24 h antes');

INSERT INTO exame_solicitado (id_exame, id_atendimento, id_tipo_exame, data_solicitacao,
                              indicacao_clinica, data_realizacao, resultado, data_registro_resultado)
SELECT row_number() OVER (ORDER BY a.id_atendimento),
       a.id_atendimento,
       ((a.id_atendimento * 7) % 13) + 1,
       a.data_hora::date,
       pg_temp.pick(ARRAY['Investigação diagnóstica', 'Acompanhamento de rotina',
                          'Avaliação pré-operatória', 'Controle de tratamento'], a.id_atendimento),
       x.realizacao,
       CASE WHEN x.realizacao IS NOT NULL
            THEN pg_temp.pick(ARRAY['Dentro dos valores de referência',
                                    'Alteração discreta, sem significado clínico',
                                    'Alterado, ver laudo anexo'], a.id_atendimento) END,
       CASE WHEN x.realizacao IS NOT NULL THEN x.realizacao + 1 + TIME '10:00' END
FROM atendimento a
CROSS JOIN LATERAL (
    SELECT CASE WHEN a.data_hora < TIMESTAMP '2026-11-05 00:00' AND a.id_atendimento % 4 <> 0
                THEN a.data_hora::date + (a.id_atendimento % 9) END AS realizacao
) AS x
WHERE a.id_atendimento % 10 IN (0, 3, 7);

-- ---------------------------------------------------------------------
-- Ajusta as sequências SERIAL para depois dos ids inseridos explicitamente
-- ---------------------------------------------------------------------
DO $$
BEGIN
    PERFORM setval(pg_get_serial_sequence('usuario', 'id_usuario'), (SELECT max(id_usuario) FROM usuario));
    PERFORM setval(pg_get_serial_sequence('especialidade', 'id_especialidade'), (SELECT max(id_especialidade) FROM especialidade));
    PERFORM setval(pg_get_serial_sequence('consultorio', 'id_consultorio'), (SELECT max(id_consultorio) FROM consultorio));
    PERFORM setval(pg_get_serial_sequence('paciente', 'id_paciente'), (SELECT max(id_paciente) FROM paciente));
    PERFORM setval(pg_get_serial_sequence('responsavel_legal', 'id_responsavel'), (SELECT max(id_responsavel) FROM responsavel_legal));
    PERFORM setval(pg_get_serial_sequence('convenio', 'id_convenio'), (SELECT max(id_convenio) FROM convenio));
    PERFORM setval(pg_get_serial_sequence('carteirinha', 'id_carteirinha'), (SELECT max(id_carteirinha) FROM carteirinha));
    PERFORM setval(pg_get_serial_sequence('consulta', 'id_consulta'), (SELECT max(id_consulta) FROM consulta));
    PERFORM setval(pg_get_serial_sequence('atendimento', 'id_atendimento'), (SELECT max(id_atendimento) FROM atendimento));
    PERFORM setval(pg_get_serial_sequence('receita', 'id_receita'), (SELECT max(id_receita) FROM receita));
    PERFORM setval(pg_get_serial_sequence('tipo_exame', 'id_tipo_exame'), (SELECT max(id_tipo_exame) FROM tipo_exame));
    PERFORM setval(pg_get_serial_sequence('exame_solicitado', 'id_exame'), (SELECT max(id_exame) FROM exame_solicitado));
END $$;

DROP TABLE horario, remarcacao, menor;

COMMIT;

-- ---------------------------------------------------------------------
-- Atualiza as estatísticas do otimizador
-- ---------------------------------------------------------------------
ANALYZE;

-- Resumo da carga
SELECT * FROM (
SELECT 'usuario' AS tabela, count(*) AS linhas FROM usuario
UNION ALL SELECT 'medico', count(*) FROM medico
UNION ALL SELECT 'recepcionista', count(*) FROM recepcionista
UNION ALL SELECT 'administrador', count(*) FROM administrador
UNION ALL SELECT 'especialidade', count(*) FROM especialidade
UNION ALL SELECT 'medico_especialidade', count(*) FROM medico_especialidade
UNION ALL SELECT 'consultorio', count(*) FROM consultorio
UNION ALL SELECT 'escala_expediente', count(*) FROM escala_expediente
UNION ALL SELECT 'bloqueio_medico', count(*) FROM bloqueio_medico
UNION ALL SELECT 'bloqueio_consultorio', count(*) FROM bloqueio_consultorio
UNION ALL SELECT 'paciente', count(*) FROM paciente
UNION ALL SELECT 'cep', count(*) FROM cep
UNION ALL SELECT 'responsavel_legal', count(*) FROM responsavel_legal
UNION ALL SELECT 'paciente_responsavel', count(*) FROM paciente_responsavel
UNION ALL SELECT 'convenio', count(*) FROM convenio
UNION ALL SELECT 'carteirinha', count(*) FROM carteirinha
UNION ALL SELECT 'consulta', count(*) FROM consulta
UNION ALL SELECT 'consulta_convenio', count(*) FROM consulta_convenio
UNION ALL SELECT 'atendimento', count(*) FROM atendimento
UNION ALL SELECT 'receita', count(*) FROM receita
UNION ALL SELECT 'item_receita', count(*) FROM item_receita
UNION ALL SELECT 'tipo_exame', count(*) FROM tipo_exame
UNION ALL SELECT 'exame_solicitado', count(*) FROM exame_solicitado
) AS resumo ORDER BY linhas DESC;
