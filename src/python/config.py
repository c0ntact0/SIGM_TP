"""Configuração da aplicação SIGM."""
import os
from entrada import ler_input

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


def configure_connection():
    """Selecionar a base de dados e o utilizador antes de ligar."""
    options = connection_options()
    default_user = os.environ.get("PGUSER")
    print("\n=== Configuração da ligação PostgreSQL ===")
    database = ler_input(f"Base de dados [{options['dbname']}]: ").strip()
    user = ler_input(f"Utilizador [{default_user or 'predefinido pelo PostgreSQL'}]: ").strip()
    if database:
        options["dbname"] = database
    if user:
        options["user"] = user
    elif default_user:
        options["user"] = default_user
    return options
