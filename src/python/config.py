"""Configuração da aplicação SIGM."""
import os

DEFAULT_DATABASE = "sigm_tp"
DEFAULT_TIME_STEP = 0.1


def connection_options():
    # Os restantes parâmetros (host, porta, utilizador e credenciais)
    # são resolvidos pelo libpq: ambiente, serviço e ficheiro pgpass.
    return {
        "dbname": os.environ.get("PGDATABASE") or DEFAULT_DATABASE,
        "connect_timeout": 5,
        "application_name": "SIGM_TP",
    }
