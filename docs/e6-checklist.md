# E6 — Clínica Médica

Este é o checklist de trabalho do repositório, não a versão final da entrega.

## Incorporado

- A consulta 8 foi trocada por contagem de médicos por especialidade com
  `RIGHT OUTER JOIN`. A consulta 2 continua a responder à pergunta sobre
  médicos com mais de cinco consultas.
- Dez médicos não têm escala às segundas e sextas. A geração dos horários
  consulta a própria tabela de escalas, para não criar agendamentos nesses
  dias para esses médicos.
- A carga mantém a tabela `cep` normalizada.
- As regras RN05 (máximo de 15 consultas ativas por médico por dia) e
  RN09 (titularidade e validade da carteirinha) têm gatilhos e testes.
- Os dois índices, as consultas de comparação, os planos reais e o caso
  sem uso do índice estão em [Experimentos da E6](../entrega/sql/experimentos.md).

## Validação da consolidação

A carga gerou 246.511 consultas, 190.061 atendimentos e 180 escalas.
As 12 consultas e as duas visões executaram. Os 54 testes declarativos
passaram. A consulta 7 exibiu 30 de 40 médicos; nenhum agendamento ficou
fora da escala. O teste da RN05 aceitou 15 e barrou a 16ª consulta.
A execução dos testes de integridade, dos gatilhos e das medições foi
revalidada no PostgreSQL 15.20.

## A fechar para o ZIP da E6

- Incluir os scripts `sql/06_triggers.sql`, `sql/06_testes_triggers.sql`,
  `sql/07_indices.sql`, `sql/experimentos.sql` e `sql/experimentos.md`.
- `app/` e LEIAME: incluir no ZIP o protótipo mantido separadamente
  pelo grupo. Reservar a demonstração das duas telas (inserção e consulta
  com parâmetro). A consulta deve usar parâmetros vinculados no SQL,
  não concatenação de texto.
- `relatorio_final.pdf`: consolidar as correções das etapas E1 a E5,
  atualizar consultas e volumes da carga, incluir gatilhos, experimentos,
  protótipo e completar o Apêndice A de uso de ferramentas de IA.
- `slides.pdf`: finalizar os slides. A apresentação tem **15 minutos por
  equipe**, com protótipo ao vivo, **ao menos duas consultas da seção 6
  executadas na hora** e tempo reservado para arguição.

## Roteiro inicial para os 15 minutos

| Tempo | Conteúdo |
| --- | --- |
| 0:00–1:00 | Problema: gerir a agenda e o atendimento da clínica. |
| 1:00–3:00 | Recorte do modelo: Consulta, Médico, Paciente, Consultório e Atendimento. DER completo como slide de apoio. |
| 3:00–6:00 | Rodar Q7 (divisão, 30 de 40) e Q8 (RIGHT JOIN) ao vivo, se o grupo confirmar a seleção. |
| 6:00–9:00 | Demonstrar inserção e consulta parametrizada no protótipo. |
| 9:00–12:00 | Mostrar gatilhos e resultados reais dos dois experimentos. |
| 12:00–15:00 | Arguição. Cada integrante deve conhecer o fluxo completo. |

Use os resultados registrados dos experimentos. Para a Q8, uma
especialidade temporária sem vínculo pode demonstrar a linha com contagem
zero; inserir e desfazer dentro da mesma transação.
