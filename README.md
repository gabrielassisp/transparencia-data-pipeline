# Pipeline de dados do Portal da Transparência

[![CI](https://github.com/gabrielassisp/transparencia-data-pipeline/actions/workflows/ci.yml/badge.svg)](https://github.com/gabrielassisp/transparencia-data-pipeline/actions/workflows/ci.yml)

Pipeline de engenharia de dados com dados públicos do Governo Federal: ingestão da API do Portal da Transparência, data lake em camadas no GCP e modelagem dimensional com dbt, orquestrado pelo Airflow.

A arquitetura é baseada em uma plataforma que construí profissionalmente com Airflow, dbt e PostgreSQL, reimplementada do zero com dados públicos.

## Arquitetura

```
API REST / arquivos mensais
        │  ingestion/ (Python: paginação, rate limit, retry)
        ▼
GCS  bronze/<dominio>/ano=YYYY/mes=MM/dados.parquet   (JSON bruto + metadados de carga)
        │  BigQuery: tabelas externas (Terraform)
        ▼
dbt  silver: staging (tipagem) → intermediate (incremental, merge)
        ▼
dbt  gold: fatos e dimensões, particionados e clusterizados
        ▼
Power BI (dashboard/transparencia-dashboard.pbix)

Orquestração: Airflow · Infra: Terraform · CI: GitHub Actions
```

## Decisões de engenharia

- **Ingestão idempotente.** Cada execução grava uma única partição (`ano=/mes=`) e a sobrescreve. Reprocessar um mês não duplica dados.
- **Backfill e incremental na mesma DAG.** `catchup=True`: cada execução lógica processa só o mês do seu intervalo.
- **Rate limit da API.** A API permite 700 req/min entre 00h e 06h, 400 req/min no resto do dia e 180 req/min nos endpoints restritos. O cliente espaça as chamadas com 10% de margem, e a DAG roda às 02h com `max_active_runs=1`.
- **Retry com backoff exponencial** em 429 e 5xx. Erros 4xx falham na hora, sem insistir.
- **Bronze sem schema.** O payload é guardado como JSON bruto; a tipagem fica no dbt. Mudanças na API não quebram a ingestão.
- **Particionamento e clustering** nos modelos incrementais e na gold, com trava de custo (`maximum_bytes_billed`) no perfil do dbt.
- **Qualidade:** testes genéricos, `dbt_utils`, `dbt_expectations` e testes singulares de plausibilidade.

## Como rodar

```bash
cp .env.example .env            # preencha TRANSPARENCIA_API_KEY
pip install -r requirements-dev.txt
pytest                           # testes do cliente e da ingestão

# Extração avulsa (grava em ./data com STORAGE_BACKEND=local)
python -m ingestion.extract bolsa_familia_municipio --ano 2026 --mes 1

# Airflow local
docker compose up -d             # http://localhost:8080 (usuário/senha nos logs do container)

# Infra no GCP
cd infra && cp terraform.tfvars.example terraform.tfvars && terraform init && terraform apply
```

## Plano

| Etapa | Entrega | Status |
|---|---|---|
| 1. Setup | repositório, Docker Compose, Terraform | ✅ esqueleto |
| 2. Ingestão | cliente com paginação, rate limit e retry, testes | ✅ esqueleto |
| 3. Histórico | backfill de 2–3 anos, tabela de auditoria no BigQuery | ⏳ |
| 4. dbt | staging, incremental, estrela, SCD2 de favorecidos | 🚧 Bolsa Família iniciado |
| 5. Otimização | comparação de custo com e sem partição/cluster | ⏳ |
| 6. CI e docs | dbt build no CI, `dbt docs` no GitHub Pages | 🚧 CI Python pronto |
| 7. Visualização | dashboard e resultados | ⏳ |

## Fonte

Dados do [Portal da Transparência](https://portaldatransparencia.gov.br) (CGU), via API pública com chave gratuita.

## Primeira carga real

| Data | Recorte | Requisições | Linhas | Duração |
|---|---|---|---|---|
| 13/12/2026 | Novo Bolsa Família, out/2025, 853 municípios de MG | 853 | 853 | 836 s (~14 min) |

A carga roda pelo workflow manual **Carga real** (aba Actions), com a chave guardada como segredo do repositório. O tempo é dominado pelo limite de 180 requisições por minuto do endpoint, que exige uma chamada por município.

## Rodando no GCP pelo GitHub Actions

Configuração única no Google Cloud (projeto já criado e com faturamento ativo):

1. IAM e administrador → Contas de serviço → criar `pipeline-transparencia` com os papéis **Administrador do BigQuery** e **Administrador do Storage**.
2. Na conta criada → Chaves → Adicionar chave → JSON.
3. No GitHub (Settings → Secrets and variables → Actions), cadastrar `GCP_PROJECT` (ID do projeto) e `GCP_SA_KEY` (o conteúdo do JSON).

Ordem de execução na aba Actions:

1. **Infra (Terraform no GCP)** com `plan` e depois `apply`: cria o bucket do data lake, os datasets e as tabelas externas da bronze.
2. **Carga real**: grava o Parquet direto no bucket.
3. **dbt (BigQuery)**: roda sozinho ao fim de cada carga bem-sucedida (ou manualmente) e executa modelos e testes.

## Execução completa no GCP (13/12/2026)

| Etapa | Resultado |
|---|---|
| Terraform | bucket, datasets e tabelas externas importados para o estado remoto; 0 recursos destruídos |
| Carga (out/2025, MG) | 853 requisições, 853 linhas, 321 s, gravadas em `gs://…-transparencia-lake/bronze/…` |
| dbt build | 4 modelos e 8 testes, todos aprovados (merge incremental de 853 linhas, 12,6 MiB processados) |
| Gold | `fct_bolsa_familia_mensal` com 29,9 mil linhas (853 municípios × meses carregados) |

Buscar só a página 1 por município cortou a carga de 836 s para 321 s (‑62%), porque o endpoint devolve um registro por consulta.

## Histórico de órgãos (SCD tipo 2)

Órgãos do governo federal mudam de nome e de vinculação (reestruturação de ministérios, por exemplo). O snapshot `snap_orgaos` guarda cada versão com `dbt_valid_from` e `dbt_valid_to`, e a `dim_orgao` expõe essas versões com uma chave substituta (`sk_orgao`). A `fct_despesas_orgao_anual` liga cada ano de despesa à versão do órgão vigente naquele ano, então um relatório de 2023 mostra o órgão como ele se chamava em 2023.

## Dashboard (Power BI)

A camada de consumo é um relatório Power BI conectado direto ao BigQuery (`transparencia_gold`), com autenticação por conta de serviço. O arquivo está em [`dashboard/transparencia-dashboard.pbix`](dashboard/transparencia-dashboard.pbix).

O modelo usa as quatro tabelas da gold em esquema estrela (`fct_bolsa_familia_mensal` → `dim_municipio`, `fct_despesas_orgao_anual` → `dim_orgao` pela chave substituta do SCD) e uma tabela só de medidas DAX.

Páginas:

- **Resumo:** indicadores das duas fontes, evolução mensal do Bolsa Família e despesas por ano.
- **Bolsa Família:** valor e beneficiados do último mês, variação mensal, valor médio por beneficiado e ranking de municípios de MG.
- **Despesas Federais:** empenhado, pago, a pagar, taxa de execução e variação anual, com detalhe por órgão superior.

2026 é ano parcial nas despesas, então a variação anual compara um ano incompleto com o anterior.

Para abrir: Power BI Desktop → Configurações da fonte de dados → credencial do BigQuery (conta de serviço com leitura em `transparencia_gold`) → Atualizar.
