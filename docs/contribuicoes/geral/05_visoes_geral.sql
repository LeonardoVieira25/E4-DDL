-- =====================================================================
-- 05_visoes_geral.sql
-- Visões de acesso por ator. Em cada uma: quem acessa, por que existe
-- e se o PostgreSQL a atualiza diante do esquema em 01_esquema.sql.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Agenda do dia para a recepção
-- Ator: recepcionista.
-- Justificativa: a recepção acompanha as consultas ainda por ocorrer
--           (agendadas ou confirmadas), com horário, paciente e telefone,
--           médico e especialidades, consultório e andar, para organizar
--           a chegada e a sala. Não inclui cancelamento nem prontuário.
-- Atualizável: não.
-- Análise: o PostgreSQL só reescreve INSERT, UPDATE e DELETE de uma visão
--           quando o FROM tem uma única tabela (ou outra visão atualizável),
--           sem agregação, e com colunas que são referências simples.
--           Esta visão junta consulta, paciente, usuario e consultorio.
--           especialidades é uma subconsulta com string_agg, não uma coluna
--           base. paciente, telefone, médico, consultório e andar vêm de
--           outras tabelas. O esquema não define INSTEAD OF trigger para
--           compensar isso. O filtro de status não é o que impede a
--           atualização: o obstáculo é a junção e a expressão.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_agenda_recepcao AS
SELECT c.id_consulta,
       c.data_hora_inicio,
       c.data_hora_fim,
       c.status,
       p.nome            AS paciente,
       p.telefone        AS telefone_paciente,
       u.nome            AS medico,
       (SELECT string_agg(e.nome, ', ' ORDER BY e.nome)
          FROM medico_especialidade me
          JOIN especialidade e ON e.id_especialidade = me.id_especialidade
         WHERE me.id_medico = c.id_medico) AS especialidades,
       co.identificacao  AS consultorio,
       co.andar
FROM consulta c
     JOIN paciente    p  ON p.id_paciente     = c.id_paciente
     JOIN usuario     u  ON u.id_usuario      = c.id_medico
     JOIN consultorio co ON co.id_consultorio = c.id_consultorio
WHERE c.status IN ('AGENDADA', 'CONFIRMADA');


-- ---------------------------------------------------------------------
-- Registro clínico do atendimento
-- Ator: médico.
-- Justificativa: o médico grava e corrige o conteúdo clínico do
--           atendimento (data e hora do registro, sintomas, diagnóstico
--           e observações). A visão abre só a tabela atendimento, sem
--           agenda, paciente, convênio ou cancelamento, que permanecem
--           com a recepção. O médico da consulta está em consulta.id_medico;
--           trazê-lo para cá exigiria junção e a visão deixaria de ser
--           atualizável.
-- Atualizável: sim (INSERT, UPDATE e DELETE reescritos para atendimento).
-- Análise: há uma única tabela no FROM e a lista só tem colunas simples
--           de atendimento, sem expressão, agregação, DISTINCT, GROUP BY,
--           LIMIT ou operação de conjunto. As restrições do esquema
--           continuam valendo na escrita:
--           - id_atendimento é SERIAL e chave primária; o INSERT pode
--             omiti-lo.
--           - id_consulta é obrigatório, referencia consulta (ON DELETE
--             RESTRICT, ON UPDATE CASCADE) e é único
--             (uq_atendimento_consulta): a consulta precisa existir e
--             ainda não ter atendimento.
--           - data_hora, sintomas e diagnostico são obrigatórios.
--             ck_atendimento_sintomas e ck_atendimento_diagnostico
--             rejeitam texto vazio. observacoes pode ser nula.
--           - DELETE falha se já existir receita ou exame_solicitado
--             para o atendimento (as duas FKs usam ON DELETE RESTRICT).
--           - alterar id_atendimento propaga para receita e
--             exame_solicitado (ON UPDATE CASCADE).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_atendimento_medico AS
SELECT id_atendimento,
       id_consulta,
       data_hora,
       sintomas,
       diagnostico,
       observacoes
FROM atendimento;
