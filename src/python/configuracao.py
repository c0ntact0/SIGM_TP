"""Gestão da configuração do modelo relacional."""
import math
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


# Ordem dos atributos no SELECT, INSERT, UPDATE e formulário.
OBJECT_TYPE_FIELDS = (
    ("velocidade_max", "Velocidade máxima (m/s)"),
    ("aceleracao_max", "Aceleração máxima (m/s²)"),
    ("velocidade_angular_max", "Velocidade angular máxima (°/s)"),
    ("aceleracao_angular_max", "Aceleração angular máxima (°/s²)"),
    ("distancia_visao", "Distância de visão (m)"),
    ("angulo_visao", "Abertura total do campo de visão (°)"),
    ("distancia_proximidade", "Distância de proximidade (m)"),
    ("aceleracao_vaguear", "Aceleração nominal ao vaguear (m/s²)"),
    ("velocidade_vaguear", "Velocidade de cruzeiro ao vaguear (m/s)"),
)
OBJECT_TYPE_COLUMNS = ("nome",) + tuple(field[0] for field in OBJECT_TYPE_FIELDS)
ANGULAR_FIELDS = {"velocidade_angular_max", "aceleracao_angular_max", "angulo_visao"}
OBJECT_TYPE_PRESETS = {
    "4": ("Perseguidor", 12., 6., 2., 2., 150., math.pi / 1.5, 20., 3., 4.),
    "5": ("Presa", 8., 4., 2., 2., 150., math.pi / 1.5, 20., 2., 3.),
}
OBJECT_TYPE_OPTIONS = {
    "1": "Listar",
    "2": "Criar manualmente",
    "3": "Alterar",
    "4": "Criar perfil Perseguidor",
    "5": "Criar perfil Presa",
    "0": "Voltar",
}


def listar_tipos_objecto(conn):
    with conn.cursor() as cur:
        cur.execute(
            "SELECT id, " + ", ".join(OBJECT_TYPE_COLUMNS)
            + " FROM tipo_objecto_movel ORDER BY id"
        )
        return cur.fetchall()


def criar_tipo_objecto(conn, values):
    with conn.cursor() as cur:
        cur.execute(
            "INSERT INTO tipo_objecto_movel (" + ", ".join(OBJECT_TYPE_COLUMNS)
            + ") VALUES (" + ", ".join(["%s"] * len(OBJECT_TYPE_COLUMNS))
            + ") RETURNING id", values
        )
        return cur.fetchone()[0]


def alterar_tipo_objecto(conn, id_tipo, values):
    with conn.cursor() as cur:
        cur.execute(
            "UPDATE tipo_objecto_movel SET "
            + ", ".join(col + " = %s" for col in OBJECT_TYPE_COLUMNS)
            + " WHERE id = %s RETURNING id", (*values, id_tipo)
        )
        return cur.fetchone() is not None


def ler_real(prompt, default=None, maximo=None):
    while True:
        raw = input(prompt).strip()
        try:
            value = default if not raw else float(raw)
            if (value is not None and math.isfinite(value) and value >= 0
                    and (maximo is None or value <= maximo)):
                return value
        except ValueError:
            pass
        print("Introduz um número real finito e não negativo"
              + (f", até {maximo}" if maximo is not None else "") + ".")


def ler_tipo_objecto(row=None):
    nome = ler_nome("Nome: " if row is None else f"Nome [{row[1]}]: ",
                    default=None if row is None else row[1])
    values = [nome]
    for i, (column, label) in enumerate(OBJECT_TYPE_FIELDS):
        default = row[i + 2] if row is not None else (
            0.0 if column in ("aceleracao_vaguear", "velocidade_vaguear") else None)
        maximo = None
        if column == "angulo_visao":
            maximo = 360.0
        elif column == "aceleracao_vaguear":
            maximo = values[2]
        elif column == "velocidade_vaguear":
            maximo = values[1]
        angular = column in ANGULAR_FIELDS
        display_default = math.degrees(default) if angular and default is not None else default
        prompt = label + (f" [{display_default:.12g}]" if display_default is not None else "") + ": "
        value = ler_real(prompt, default=display_default, maximo=maximo)
        # Preservar exatamente o valor armazenado quando não é alterado.
        values.append(default if angular and default is not None and value == display_default
                      else math.radians(value) if angular else value)
    return tuple(values)


def mostrar_tipos_objecto(rows):
    if not rows:
        print("Não existem tipos de objetos móveis.")
        return
    for row in rows:
        print(f"\nID {row[0]} — {row[1]}")
        for (column, label), value in zip(OBJECT_TYPE_FIELDS, row[2:]):
            if column in ANGULAR_FIELDS:
                value = math.degrees(value)
            print(f"  {label}: {value:.12g}")


def menu_tipos_objecto(conn):
    while True:
        choice = choose("Tipos de objetos móveis", OBJECT_TYPE_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_tipos_objecto(listar_tipos_objecto(conn))
            elif choice == "2":
                id_tipo = criar_tipo_objecto(conn, ler_tipo_objecto())
                print(f"Tipo de objeto móvel criado: ID {id_tipo}.")
            elif choice in OBJECT_TYPE_PRESETS:
                values = OBJECT_TYPE_PRESETS[choice]
                mostrar_tipos_objecto([("novo", *values)])
                id_tipo = criar_tipo_objecto(conn, values)
                print(f"Perfil {values[0]} criado: ID {id_tipo}.")
            else:
                rows = listar_tipos_objecto(conn)
                mostrar_tipos_objecto(rows)
                if not rows:
                    continue
                raw = input("ID a alterar (Enter para cancelar): ").strip()
                if not raw:
                    continue
                try:
                    id_tipo = int(raw)
                except ValueError:
                    print("ID inválido.")
                    continue
                row = next((r for r in rows if r[0] == id_tipo), None)
                if row is None:
                    print("Tipo de objeto móvel inexistente.")
                    continue
                if alterar_tipo_objecto(conn, id_tipo, ler_tipo_objecto(row)):
                    print("Tipo de objeto móvel alterado.")
                else:
                    print("Tipo de objeto móvel inexistente.")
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
        elif choice == "2":
            menu_tipos_objecto(conn)
        else:
            print(f"{CONFIG_OPTIONS[choice]}: funcionalidade por implementar.")
