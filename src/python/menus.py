"""Menus de terminal, independentes da lógica da base de dados."""
import psycopg
from entrada import ler_input, OperacaoCancelada
from database import connection_info, relation_counts

MAIN_OPTIONS = {
    "1": "Configuração",
    "2": "Cenários",
    "3": "Simulação",
    "4": "Histórico",
    "5": "Informações da base de dados",
    "0": "Sair",
}

INFO_OPTIONS = {
    "1": "Consultar ligação",
    "2": "Consultar número de registos",
    "0": "Voltar",
}


def choose(title, options):
    while True:
        print(f"\n=== {title} ===")
        for key, label in options.items():
            print(f"{key}. {label}")
        try:
            choice = ler_input("Opção: ")
        except OperacaoCancelada:
            if options.get("0") != "Sair":
                return "0"
            print("Já estás no menu principal.")
            continue
        if choice in options:
            return choice
        print("Opção inválida.")


def database_menu(conn):
    while True:
        choice = choose("Informações da base de dados", INFO_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                db, user, pg, gis = connection_info(conn)
                print(f"Base de dados: {db}")
                print(f"Utilizador PostgreSQL: {user}")
                print(f"PostgreSQL: {pg}")
                print(f"PostGIS: {gis}")
            else:
                for name, count in relation_counts(conn):
                    print(f"{name:24} {count:>8}")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise


def main_menu(conn):
    while True:
        choice = choose("SIGM — Simulação de objetos móveis", MAIN_OPTIONS)
        if choice == "0":
            return
        if choice == "1":
            from configuracao import menu_configuracao
            menu_configuracao(conn)
        elif choice == "2":
            from cenarios import menu_cenarios
            menu_cenarios(conn)
        elif choice == "3":
            from simulacao import menu_simulacao
            menu_simulacao(conn)
        elif choice == "4":
            from historico import menu_historico
            menu_historico(conn)
        elif choice == "5":
            database_menu(conn)
        else:
            print(f"{MAIN_OPTIONS[choice]}: funcionalidade por implementar.")
