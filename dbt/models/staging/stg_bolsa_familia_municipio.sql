-- Interpreta o JSON bruto da bronze. Campos conferidos com a carga real de
-- out/2025 (MG, 853 municípios). Exemplo de payload:
-- {"dataReferencia": "2025-10-01", "id": 139126309,
--  "municipio": {"codigoIBGE": "3100104", "nomeIBGE": "ABADIA DOS DOURADOS",
--                "codigoRegiao": "3", "nomeRegiao": "SUDESTE",
--                "uf": {"sigla": "MG", "nome": "MINAS GERAIS"}},
--  "quantidadeBeneficiados": 385, "tipo": {"id": 8, "descricao": "Novo Bolsa Família"},
--  "valor": 258814.0}
with origem as (
    select payload, _carregado_em
    from {{ source('bronze', 'bolsa_familia_municipio') }}
)
select
    safe_cast(json_value(payload, '$.id') as int64)                     as id_registro,
    json_value(payload, '$.municipio.codigoIBGE')                       as cod_municipio_ibge,
    json_value(payload, '$.municipio.nomeIBGE')                         as nome_municipio,
    json_value(payload, '$.municipio.uf.sigla')                         as uf,
    json_value(payload, '$.municipio.nomeRegiao')                       as regiao,
    date_trunc(safe.parse_date('%Y-%m-%d', json_value(payload, '$.dataReferencia')), month) as mes_referencia,
    json_value(payload, '$.tipo.descricao')                             as programa,
    safe_cast(json_value(payload, '$.valor') as numeric)                as valor_total,
    safe_cast(json_value(payload, '$.quantidadeBeneficiados') as int64) as qtd_beneficiados,
    timestamp(_carregado_em)                                            as carregado_em
from origem
