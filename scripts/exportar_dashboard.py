"""Exporta agregados das tabelas gold para dashboard/data.json.

Roda no workflow do dbt, depois do build. O dashboard do portfólio lê este
arquivo direto do GitHub, então ele se atualiza a cada execução do pipeline.
Só sai daqui dado agregado e público (Portal da Transparência).
"""
from __future__ import annotations

import json
import os
from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path

from google.cloud import bigquery

PROJETO = os.environ["GCP_PROJECT"]
GOLD = f"`{PROJETO}.transparencia_gold`"
SAIDA = Path(__file__).resolve().parent.parent / "dashboard" / "data.json"

CONSULTAS = {
    "resumo": f"""
        select
          (select count(*) from {GOLD}.fct_bolsa_familia_mensal) as linhas_bolsa_familia,
          (select count(distinct cod_municipio_ibge) from {GOLD}.fct_bolsa_familia_mensal) as municipios,
          (select count(distinct mes_referencia) from {GOLD}.fct_bolsa_familia_mensal) as meses,
          (select min(mes_referencia) from {GOLD}.fct_bolsa_familia_mensal) as primeiro_mes,
          (select max(mes_referencia) from {GOLD}.fct_bolsa_familia_mensal) as ultimo_mes,
          (select count(*) from {GOLD}.fct_despesas_orgao_anual) as linhas_despesas,
          (select count(distinct cod_orgao) from {GOLD}.dim_orgao) as orgaos,
          (select count(*) from {GOLD}.dim_orgao) as versoes_orgaos,
          (select count(distinct ano) from {GOLD}.fct_despesas_orgao_anual) as anos_despesas
    """,
    "bf_mensal": f"""
        select mes_referencia as mes, sum(valor_total) as valor_total,
               sum(qtd_beneficiados) as beneficiados
        from {GOLD}.fct_bolsa_familia_mensal
        group by 1 order by 1
    """,
    "bf_municipios_ultimo_mes": f"""
        with ultimo as (select max(mes_referencia) m from {GOLD}.fct_bolsa_familia_mensal)
        select d.nome_municipio as municipio, f.valor_total, f.qtd_beneficiados as beneficiados,
               round(f.valor_medio_por_beneficiario, 2) as valor_medio
        from {GOLD}.fct_bolsa_familia_mensal f
        join {GOLD}.dim_municipio d using (cod_municipio_ibge)
        where f.mes_referencia = (select m from ultimo)
        order by f.valor_total desc
    """,
    "despesas_anual": f"""
        select ano, sum(valor_empenhado) as empenhado, sum(valor_liquidado) as liquidado,
               sum(valor_pago) as pago
        from {GOLD}.fct_despesas_orgao_anual
        group by 1 order by 1
    """,
    "despesas_superiores_ultimo_ano": f"""
        with ultimo as (select max(ano) a from {GOLD}.fct_despesas_orgao_anual)
        select o.nome_orgao_superior as orgao_superior, count(distinct f.cod_orgao) as orgaos,
               sum(f.valor_empenhado) as empenhado, sum(f.valor_pago) as pago,
               safe_divide(sum(f.valor_pago), sum(f.valor_empenhado)) as taxa_execucao
        from {GOLD}.fct_despesas_orgao_anual f
        join {GOLD}.dim_orgao o using (sk_orgao)
        where f.ano = (select a from ultimo)
        group by 1 order by pago desc
    """,
    "orgaos_com_historico": f"""
        select cod_orgao, array_agg(struct(nome_orgao as nome, nome_orgao_superior as superior,
               date(valido_de) as de, date(valido_ate) as ate) order by valido_de) as versoes
        from {GOLD}.dim_orgao
        group by 1 having count(*) > 1
    """,
}


def _json(v):
    if isinstance(v, Decimal):
        return float(v)
    if isinstance(v, (date, datetime)):
        return v.isoformat()
    raise TypeError(type(v))


def main() -> None:
    cliente = bigquery.Client(project=PROJETO)
    saida = {"atualizado_em": datetime.now(UTC).isoformat(timespec="seconds")}
    for nome, sql in CONSULTAS.items():
        linhas = [dict(r.items()) for r in cliente.query(sql).result()]
        saida[nome] = linhas[0] if nome == "resumo" else linhas
        print(f"{nome}: {len(linhas)} linhas")
    SAIDA.parent.mkdir(exist_ok=True)
    SAIDA.write_text(json.dumps(saida, ensure_ascii=False, default=_json, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
