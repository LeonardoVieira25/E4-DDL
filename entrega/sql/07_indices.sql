-- E6 / Grupo 11: índices dos experimentos. Não recriam PKs ou índices
-- de exclusão. Aplicar depois dos scripts 01 e 02, no banco do projeto.
BEGIN;

-- Agenda por faixa de horário. A segunda coluna desempata horários
-- iguais e mantém a mesma ordenação da consulta.
CREATE INDEX IF NOT EXISTS idx_e6_consulta_inicio_id
    ON consulta (data_hora_inicio, id_consulta);

-- Seleciona receitas por período antes de buscar seus itens.
-- A PK de item_receita (id_receita, num_item) já cobre a junção.
CREATE INDEX IF NOT EXISTS idx_e6_receita_data_emissao
    ON receita (data_emissao);

COMMIT;
