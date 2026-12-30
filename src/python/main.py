"""Ponto de entrada: python src/python/main.py."""
import sys
import psycopg
from config import configure_connection
from database import connect, connection_info
from menus import main_menu
from entrada import OperacaoCancelada, SairAplicacao


def main():
    try:
        print(r"Comandos: \c cancelar | \q ou \s sair")
        while True:
            try:
                options = configure_connection()
                break
            except OperacaoCancelada:
                print("Configuração da ligação cancelada; introduz novamente os dados.")
        with connect(options) as conn:
            db, user, _, _ = connection_info(conn)
            print(f"SIGM_TP | Base de dados: {db} | Utilizador: {user}")
            main_menu(conn)
    except (KeyboardInterrupt, EOFError, SairAplicacao):
        print("\nAplicação terminada.")
        return 0
    except psycopg.Error as exc:
        print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}",
              file=sys.stderr)
        return 1
    print("Aplicação terminada.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
