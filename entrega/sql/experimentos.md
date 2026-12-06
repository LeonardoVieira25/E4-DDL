# E6 — Experimentos com índices (Grupo 11)

## Como reproduzir

Use um banco de **teste** recém-carregado com `db/01_esquema.sql` e
`db/02_carga.sql`, ainda sem os índices da E6. Os índices do esquema, das
chaves e das restrições devem continuar ativos; a comparação mede somente o
efeito das duas adições do `07_indices.sql`.

```sh
psql -X -v ON_ERROR_STOP=1 -d e4_teste -c 'ANALYZE;'
psql -X -v ON_ERROR_STOP=1 -d e4_teste -f entrega/sql/experimentos.sql
psql -X -v ON_ERROR_STOP=1 -d e4_teste -f entrega/sql/07_indices.sql
psql -X -v ON_ERROR_STOP=1 -d e4_teste -f entrega/sql/experimentos.sql
```

A medição abaixo usou **PostgreSQL 15.20, Linux x86-64, modo local
standalone** (sem workers paralelos), com `shared_buffers=128MB`,
`work_mem=4MB`, `random_page_cost=4` e `effective_cache_size=4GB`.
A base determinística tinha **246.511 consultas, 76.025 receitas e
152.051 itens**. Executei as mesmas consultas nas duas fases, com
`ANALYZE` antes da primeira. Para cada consulta e fase, fiz um aquecimento
e registrei a mediana de cinco `Execution Time`. Os planos em texto abaixo
são de uma execução adicional; o tempo deles pode diferir da mediana.
Nenhum tipo de varredura foi desabilitado. Conferi que os resultados das
consultas não mudaram após criar os índices.

## Resultados

| Consulta | Plano relevante, antes → depois | Custo total estimado, antes → depois | Execução mediana (ms), antes → depois | Blocos compartilhados, antes → depois |
| --- | --- | ---: | ---: | ---: |
| A · Agenda de um dia: `Seq Scan + Sort` → `Index Scan` | 6.989,490 → 479,860 | 18,691 → 0,077 | 3.280 → 11 |
| B · Receitas de um dia: `Seq Scan` → `Index Scan` em `receita` | 2.375,880 → 813,440 | 4,830 → 0,339 | 897 → 469 |
| C · Controle, período todo: `Seq Scan` em `receita` nas duas fases | 23.513,920 → 23.516,710 | 146,747 → 141,388 | 2.160 → 2.160 |

Os blocos são `shared hit + read` na raiz do primeiro plano medido de cada
fase, não blocos necessariamente lidos do disco nem a soma de todos os nós.
Custo estimado é uma unidade relativa do planejador, **não milissegundos**.
Em A e B custo e tempo diminuíram juntos, mas em proporções diferentes.
Em C o custo estimado quase não mudou e os tempos das repetições se
sobrepõem; não há ganho de índice a atribuir nesse caso. Os timings
dependem do ambiente, da carga e do cache.

### A · Agenda da clínica em um dia

Só **362 de 246.511** consultas atendem à faixa (0,15%). Antes, a tabela
era lida inteira e o resultado era ordenado. Depois, o B-tree
`idx_e6_consulta_inicio_id` encontra a faixa e já percorre as linhas na
ordem exigida por `ORDER BY data_hora_inicio, id_consulta`, sem nó `Sort`.

### B · Medicamentos mais receitados em um dia

Só **116 de 76.025 receitas** foram emitidas no dia (0,15%). O índice
`idx_e6_receita_data_emissao` evita a varredura completa de `receita`.
O `Nested Loop` com busca na PK de `item_receita` e a agregação por
medicamento continuam presentes; o índice novo não substitui a PK.

### C · Quando o índice não é usado

A consulta B, com o predicado ampliado de 2024 a 2026, inclui **76.025
de 76.025 receitas (100%)**. Mesmo com o índice de data disponível, o
PostgreSQL escolheu **`Seq Scan on receita`** nos dois planos e usou
`Hash Join` para os itens. Com seletividade tão baixa, percorrer o índice
para buscar praticamente todas as linhas da tabela não compensa.
Esse caso não foi forçado por configuração.

Referência: [PostgreSQL 15 — Using EXPLAIN](https://www.postgresql.org/docs/15/using-explain.html).

## Planos completos (amostras)

<details>
<summary>A · antes dos índices</summary>

```text
Sort  (cost=6988.81..6989.49 rows=275 width=29) (actual time=19.705..19.721 rows=362 loops=1)
  Sort Key: data_hora_inicio, id_consulta
  Sort Method: quicksort  Memory: 53kB
  Buffers: shared hit=3280
  ->  Seq Scan on consulta  (cost=0.00..6977.66 rows=275 width=29) (actual time=17.375..19.355 rows=362 loops=1)
        Filter: ((data_hora_inicio >= '2026-09-15 00:00:00'::timestamp without time zone) AND (data_hora_inicio < '2026-09-16 00:00:00'::timestamp without time zone))
        Rows Removed by Filter: 246149
        Buffers: shared hit=3280
Planning Time: 0.043 ms
Execution Time: 19.742 ms
```

</details>

<details>
<summary>A · depois dos índices</summary>

```text
Index Scan using idx_e6_consulta_inicio_id on consulta  (cost=0.42..479.86 rows=275 width=29) (actual time=0.006..0.062 rows=362 loops=1)
  Index Cond: ((data_hora_inicio >= '2026-09-15 00:00:00'::timestamp without time zone) AND (data_hora_inicio < '2026-09-16 00:00:00'::timestamp without time zone))
  Buffers: shared hit=11
Planning Time: 0.020 ms
Execution Time: 0.076 ms
```

</details>

<details>
<summary>B · antes dos índices</summary>

```text
Sort  (cost=2375.85..2375.88 rows=10 width=25) (actual time=4.949..4.950 rows=10 loops=1)
  Sort Key: (count(DISTINCT r.id_receita)) DESC, ir.medicamento
  Sort Method: quicksort  Memory: 25kB
  Buffers: shared hit=897
  ->  GroupAggregate  (cost=2374.36..2375.69 rows=10 width=25) (actual time=4.897..4.945 rows=10 loops=1)
        Group Key: ir.medicamento
        Buffers: shared hit=897
        ->  Sort  (cost=2374.36..2374.77 rows=164 width=21) (actual time=4.884..4.895 rows=232 loops=1)
              Sort Key: ir.medicamento
              Sort Method: quicksort  Memory: 39kB
              Buffers: shared hit=897
              ->  Nested Loop  (cost=0.42..2368.32 rows=164 width=21) (actual time=4.337..4.828 rows=232 loops=1)
                    Buffers: shared hit=897
                    ->  Seq Scan on receita r  (cost=0.00..1572.38 rows=82 width=4) (actual time=4.327..4.657 rows=116 loops=1)
                          Filter: ((data_emissao >= '2026-09-15'::date) AND (data_emissao < '2026-09-16'::date))
                          Rows Removed by Filter: 75909
                          Buffers: shared hit=432
                    ->  Index Scan using pk_item_receita on item_receita ir  (cost=0.42..9.69 rows=2 width=21) (actual time=0.001..0.001 rows=2 loops=116)
                          Index Cond: (id_receita = r.id_receita)
                          Buffers: shared hit=465
Planning:
  Buffers: shared hit=14
Planning Time: 0.104 ms
Execution Time: 4.968 ms
```

</details>

<details>
<summary>B · depois dos índices</summary>

```text
Sort  (cost=813.41..813.44 rows=10 width=25) (actual time=0.290..0.291 rows=10 loops=1)
  Sort Key: (count(DISTINCT r.id_receita)) DESC, ir.medicamento
  Sort Method: quicksort  Memory: 25kB
  Buffers: shared hit=469
  ->  GroupAggregate  (cost=811.92..813.25 rows=10 width=25) (actual time=0.240..0.286 rows=10 loops=1)
        Group Key: ir.medicamento
        Buffers: shared hit=469
        ->  Sort  (cost=811.92..812.33 rows=164 width=21) (actual time=0.232..0.243 rows=232 loops=1)
              Sort Key: ir.medicamento
              Sort Method: quicksort  Memory: 39kB
              Buffers: shared hit=469
              ->  Nested Loop  (cost=0.71..805.88 rows=164 width=21) (actual time=0.007..0.180 rows=232 loops=1)
                    Buffers: shared hit=469
                    ->  Index Scan using idx_e6_receita_data_emissao on receita r  (cost=0.29..9.93 rows=82 width=4) (actual time=0.003..0.015 rows=116 loops=1)
                          Index Cond: ((data_emissao >= '2026-09-15'::date) AND (data_emissao < '2026-09-16'::date))
                          Buffers: shared hit=4
                    ->  Index Scan using pk_item_receita on item_receita ir  (cost=0.42..9.69 rows=2 width=21) (actual time=0.001..0.001 rows=2 loops=116)
                          Index Cond: (id_receita = r.id_receita)
                          Buffers: shared hit=465
Planning:
  Buffers: shared hit=14
Planning Time: 0.106 ms
Execution Time: 0.305 ms
```

</details>

<details>
<summary>C · antes dos índices</summary>

```text
Sort  (cost=23513.90..23513.92 rows=10 width=25) (actual time=148.581..148.584 rows=10 loops=1)
  Sort Key: (count(DISTINCT r.id_receita)) DESC, ir.medicamento
  Sort Method: quicksort  Memory: 25kB
  Buffers: shared hit=2160, temp read=612 written=615
  ->  GroupAggregate  (cost=22373.44..23513.73 rows=10 width=25) (actual time=97.666..148.567 rows=10 loops=1)
        Group Key: ir.medicamento
        Buffers: shared hit=2160, temp read=612 written=615
        ->  Sort  (cost=22373.44..22753.51 rows=152025 width=21) (actual time=92.824..110.070 rows=152051 loops=1)
              Sort Key: ir.medicamento
              Sort Method: external merge  Disk: 4896kB
              Buffers: shared hit=2160, temp read=612 written=615
              ->  Hash Join  (cost=2522.53..6170.19 rows=152025 width=21) (actual time=17.146..59.700 rows=152051 loops=1)
                    Hash Cond: (ir.id_receita = r.id_receita)
                    Buffers: shared hit=2160
                    ->  Seq Scan on item_receita ir  (cost=0.00..3248.51 rows=152051 width=21) (actual time=0.003..11.833 rows=152051 loops=1)
                          Buffers: shared hit=1728
                    ->  Hash  (cost=1572.38..1572.38 rows=76012 width=4) (actual time=16.832..16.833 rows=76025 loops=1)
                          Buckets: 131072  Batches: 1  Memory Usage: 3697kB
                          Buffers: shared hit=432
                          ->  Seq Scan on receita r  (cost=0.00..1572.38 rows=76012 width=4) (actual time=0.007..8.657 rows=76025 loops=1)
                                Filter: ((data_emissao >= '2024-01-01'::date) AND (data_emissao < '2027-01-01'::date))
                                Buffers: shared hit=432
Planning:
  Buffers: shared hit=14
Planning Time: 0.121 ms
Execution Time: 149.178 ms
```

</details>

<details>
<summary>C · depois dos índices</summary>

```text
Sort  (cost=23516.68..23516.71 rows=10 width=25) (actual time=147.136..147.139 rows=10 loops=1)
  Sort Key: (count(DISTINCT r.id_receita)) DESC, ir.medicamento
  Sort Method: quicksort  Memory: 25kB
  Buffers: shared hit=2160, temp read=612 written=615
  ->  GroupAggregate  (cost=22376.03..23516.51 rows=10 width=25) (actual time=99.531..147.122 rows=10 loops=1)
        Group Key: ir.medicamento
        Buffers: shared hit=2160, temp read=612 written=615
        ->  Sort  (cost=22376.03..22756.16 rows=152051 width=21) (actual time=94.802..111.691 rows=152051 loops=1)
              Sort Key: ir.medicamento
              Sort Method: external merge  Disk: 4896kB
              Buffers: shared hit=2160, temp read=612 written=615
              ->  Hash Join  (cost=2522.69..6170.35 rows=152051 width=21) (actual time=17.114..62.726 rows=152051 loops=1)
                    Hash Cond: (ir.id_receita = r.id_receita)
                    Buffers: shared hit=2160
                    ->  Seq Scan on item_receita ir  (cost=0.00..3248.51 rows=152051 width=21) (actual time=0.003..12.589 rows=152051 loops=1)
                          Buffers: shared hit=1728
                    ->  Hash  (cost=1572.38..1572.38 rows=76025 width=4) (actual time=17.079..17.080 rows=76025 loops=1)
                          Buckets: 131072  Batches: 1  Memory Usage: 3697kB
                          Buffers: shared hit=432
                          ->  Seq Scan on receita r  (cost=0.00..1572.38 rows=76025 width=4) (actual time=0.004..8.794 rows=76025 loops=1)
                                Filter: ((data_emissao >= '2024-01-01'::date) AND (data_emissao < '2027-01-01'::date))
                                Buffers: shared hit=432
Planning:
  Buffers: shared hit=20
Planning Time: 0.136 ms
Execution Time: 147.453 ms
```

</details>
