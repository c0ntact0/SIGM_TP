"""Acesso direto ao PostgreSQL, sem lógica cinemática em Python."""
import psycopg
from config import connection_options

RELATIONS = (
    "tipo_terreno", "terreno", "tipo_objecto_movel", "objecto_movel",
    "mobilidade_terreno", "perseguir", "cinematica", "simulacao",
    "cinematica_hist",
)


def connect(options=None):
    # Consultas independentes não deixam transações abertas.
    # Operações compostas usarão explicitamente conn.transaction().
    return psycopg.connect(**(connection_options() if options is None else options), autocommit=True)


def connection_info(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT current_database(), current_user,
                   current_setting('server_version'), postgis_lib_version()
        """)
        return cur.fetchone()


def relation_counts(conn):
    # Identificadores SQL são compostos com Identifier, não interpolados.
    from psycopg import sql
    with conn.cursor() as cur:
        for relation in RELATIONS:
            cur.execute(sql.SQL("SELECT count(*) FROM {}").format(
                sql.Identifier(relation)))
            yield relation, cur.fetchone()[0]
