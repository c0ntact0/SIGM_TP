"""Gestão da configuração do modelo relacional."""
import psycopg
from menus import choose

CONFIG_OPTIONS = {
    "1": "Tipos de terreno",
    "2": "Tipos de objetos móveis",
    "3": "Objetos móveis",
    "4": "Fatores de mobilidade",
    "5": "Associações de perseguição",
    "0": "Voltar",
}

TERRAIN_OPTIONS = {
    "1": "Listar",
    "2": "Criar",
    "3": "Alterar",
    "0": "Voltar",
}


def listar_tipos_terreno(conn):
    with conn.cursor() as cur:
        cur.execute("SELECT id, nome, prioridade FROM tipo_terreno ORDER BY id")
        return cur.fetchall()


def criar_tipo_terreno(conn, nome, prioridade):
    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO tipo_terreno (nome, prioridade) VALUES (%s, %s) RETURNING id",
            (nome, prioridade),
        )
        return cur.fetchone()[0]


def alterar_tipo_terreno(conn, id_tipo, nome, prioridade):
    with conn.cursor() as cur:
        cur.execute(
            "UPDATE tipo_terreno SET nome = %s, prioridade = %s WHERE id = %s RETURNING id",
            (nome, prioridade, id_tipo),
        )
        return cur.fetchone() is not None


def mostrar_tipos_terreno(rows):
    if not rows:
        print("Não existem tipos de terreno.")
        return
    print(f"{'ID':>6}  {'Nome':30}  {'Prioridade':>10}")
    for id_tipo, nome, prioridade in rows:
        print(f"{id_tipo:>6}  {nome:30}  {prioridade:>10}")


def ler_nome(prompt, default=None):
    while True:
        value = input(prompt).strip()
        if value:
            return value
        if default is not None:
            return default
        print("O nome não pode estar vazio.")


def ler_inteiro(prompt, default=None, minimo=None):
    while True:
        value = input(prompt).strip()
        if not value and default is not None:
            return default
        try:
            number = int(value)
            if minimo is None or number >= minimo:
                return number
        except ValueError:
            pass
        print("Introduz um número inteiro válido.")


def menu_tipos_terreno(conn):
    while True:
        choice = choose("Tipos de terreno", TERRAIN_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_tipos_terreno(listar_tipos_terreno(conn))
            elif choice == "2":
                nome = ler_nome("Nome: ")
                prioridade = ler_inteiro("Prioridade [0]: ", default=0, minimo=0)
                id_tipo = criar_tipo_terreno(conn, nome, prioridade)
                print(f"Tipo de terreno criado: ID {id_tipo}.")
            else:
                rows = listar_tipos_terreno(conn)
                mostrar_tipos_terreno(rows)
                if not rows:
                    continue
                value = input("ID a alterar (Enter para cancelar): ").strip()
                if not value:
                    continue
                try:
                    id_tipo = int(value)
                except ValueError:
                    print("ID inválido.")
                    continue
                row = next((r for r in rows if r[0] == id_tipo), None)
                if row is None:
                    print("Tipo de terreno inexistente.")
                    continue
                nome = ler_nome(f"Nome [{row[1]}]: ", default=row[1])
                prioridade = ler_inteiro(
                    f"Prioridade [{row[2]}]: ", default=row[2], minimo=0)
                if alterar_tipo_terreno(conn, id_tipo, nome, prioridade):
                    print("Tipo de terreno alterado.")
                else:
                    print("Tipo de terreno inexistente.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise


def menu_configuracao(conn):
    while True:
        choice = choose("Configuração", CONFIG_OPTIONS)
        if choice == "0":
            return
        if choice == "1":
            menu_tipos_terreno(conn)
        else:
            print(f"{CONFIG_OPTIONS[choice]}: funcionalidade por implementar.")
