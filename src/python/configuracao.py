"""Gestão da configuração do modelo relacional."""
import math
import re
import psycopg
from menus import choose
from entrada import ler_input, OperacaoCancelada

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
        value = ler_input(prompt).strip()
        if value:
            return value
        if default is not None:
            return default
        print("O nome não pode estar vazio.")


def ler_inteiro(prompt, default=None, minimo=None):
    while True:
        value = ler_input(prompt).strip()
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
                value = ler_input("ID a alterar: ").strip()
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
        except OperacaoCancelada:
            print("Operação cancelada.")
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
OBJECT_TYPE_COLUMNS = ("nome",) + tuple(field[0] for field in OBJECT_TYPE_FIELDS) + ("perseguidor",)
ANGULAR_FIELDS = {"velocidade_angular_max", "aceleracao_angular_max", "angulo_visao"}
OBJECT_TYPE_PRESETS = {
    "4": ("Perseguidor", 12., 6., 2., 2., 150., math.pi / 1.5, 20., 3., 4., True),
    "5": ("Presa", 8., 4., 2., 2., 150., math.pi / 1.5, 20., 2., 3., False),
}
OBJECT_TYPE_OPTIONS = {
    "1": "Listar",
    "2": "Criar manualmente",
    "3": "Alterar",
    "4": "Criar perfil Perseguidor",
    "5": "Criar perfil Presa",
    "6": "Duplicar perfil",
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
        raw = ler_input(prompt).strip()
        try:
            value = default if not raw else float(raw)
            if (value is not None and math.isfinite(value) and value >= 0
                    and (maximo is None or value <= maximo)):
                return value
        except ValueError:
            pass
        print("Introduz um número real finito e não negativo"
              + (f", até {maximo}" if maximo is not None else "") + ".")


def ler_nome_tipo(conn, default=None, excluir_id=None):
    while True:
        prompt = "Nome" + (f" [{default}]" if default is not None else "")
        nome = ler_input(prompt + ": ").strip()
        nome = nome or default
        if not nome:
            print("O nome não pode estar vazio.")
            continue
        if any(r[1] == nome and r[0] != excluir_id for r in listar_tipos_objecto(conn)):
            print("Já existe um tipo com esse nome.")
            continue
        return nome


def ler_tipo_objecto(row=None, nome=None):
    if nome is None:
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
    values.append(ler_booleano("Tipo perseguidor", default=row[-1] if row is not None else False))
    return tuple(values)


def mostrar_tipos_objecto(rows):
    if not rows:
        print("Não existem tipos de objetos móveis.")
        return
    for row in rows:
        print(f"\nID {row[0]} — {row[1]} ({'Perseguidor' if row[-1] else 'Presa'})")
        for (column, label), value in zip(OBJECT_TYPE_FIELDS, row[2:]):
            if column in ANGULAR_FIELDS:
                value = math.degrees(value)
            print(f"  {label}: {value:.12g}")


def obter_ou_criar_perfil(conn, perfil):
    values = OBJECT_TYPE_PRESETS[perfil]
    for row in listar_tipos_objecto(conn):
        if row[1] == values[0]:
            if row[-1] != values[-1]:
                raise ValueError("O perfil existente tem uma classificação incompatível.")
            return row[0], False
    return criar_tipo_objecto(conn, values), True


def menu_tipos_objecto(conn):
    while True:
        choice = choose("Tipos de objetos móveis", OBJECT_TYPE_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_tipos_objecto(listar_tipos_objecto(conn))
            elif choice == "2":
                nome = ler_nome_tipo(conn)
                if nome is None:
                    continue
                id_tipo = criar_tipo_objecto(conn, ler_tipo_objecto(nome=nome))
                print(f"Tipo de objeto móvel criado: ID {id_tipo}.")
            elif choice in OBJECT_TYPE_PRESETS:
                values = OBJECT_TYPE_PRESETS[choice]
                nome = ler_nome_tipo(conn, default=values[0])
                if nome is None:
                    continue
                values = (nome, *values[1:])
                id_tipo = criar_tipo_objecto(conn, values)
                mostrar_tipos_objecto([(id_tipo, *values)])
                print(f"Perfil {nome} criado: ID {id_tipo}.")
            elif choice == "6":
                id_tipo = escolher_tipo_objecto(conn)
                if id_tipo is None:
                    continue
                row = next((r for r in listar_tipos_objecto(conn) if r[0] == id_tipo), None)
                if row is None:
                    print("Tipo de objeto móvel inexistente.")
                    continue
                nome = ler_nome_tipo(conn, default=row[1] + " (cópia)")
                if nome is None:
                    continue
                novo_id = criar_tipo_objecto(conn, (nome, *row[2:]))
                print(f"Perfil duplicado: ID {novo_id}.")
            else:
                rows = listar_tipos_objecto(conn)
                mostrar_tipos_objecto(rows)
                if not rows:
                    continue
                raw = ler_input("ID a alterar: ").strip()
                try:
                    id_tipo = int(raw)
                except ValueError:
                    print("ID inválido.")
                    continue
                row = next((r for r in rows if r[0] == id_tipo), None)
                if row is None:
                    print("Tipo de objeto móvel inexistente.")
                    continue
                nome = ler_nome_tipo(conn, default=row[1], excluir_id=id_tipo)
                if nome is None:
                    continue
                if alterar_tipo_objecto(conn, id_tipo, ler_tipo_objecto(row, nome=nome)):
                    print("Tipo de objeto móvel alterado.")
                else:
                    print("Tipo de objeto móvel inexistente.")
        except OperacaoCancelada:
            print("Operação cancelada.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise


DEFAULT_FIGURE = "POLYGON((2 0,-1 1,-1 -1,2 0))"
OBJECT_OPTIONS = {
    "1": "Listar",
    "2": "Criar manualmente",
    "3": "Alterar",
    "4": "Criar perseguidor",
    "5": "Criar presa",
    "0": "Voltar",
}


def listar_objectos(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT o.id, o.nome, o.id_tipo_objecto, t.nome, o.cor,
                   o.presa_activa, ST_AsText(o.g_figura),
                   c.estado::text, c.activo, t.perseguidor
            FROM objecto_movel o
            JOIN tipo_objecto_movel t ON t.id = o.id_tipo_objecto
            JOIN cinematica c ON c.id_objecto = o.id
            ORDER BY o.id
        """)
        return cur.fetchall()


def inserir_objecto(conn, nome, id_tipo, cor, presa_activa, figura):
    """Inserção interna; deve ser chamada dentro de uma transação."""
    with conn.cursor() as cur:
        cur.execute("""
            INSERT INTO objecto_movel
                (nome, id_tipo_objecto, cor, presa_activa, g_figura)
            VALUES (%s, %s, %s, %s, ST_GeomFromText(%s, 0))
            RETURNING id
        """, (nome, id_tipo, cor, presa_activa, figura))
        id_objecto = cur.fetchone()[0]
        cur.execute("""
            INSERT INTO cinematica
                (id_objecto, g_posicao, orientacao, velocidade, aceleracao)
            VALUES (%s, ST_MakePoint(0, 0), 0,
                    ROW(ROW(0, 0)::t_vector, 0)::t_velocidade,
                    ROW(ROW(0, 0)::t_vector, 0)::t_aceleracao)
        """, (id_objecto,))
        return id_objecto


def criar_objecto(conn, nome, id_tipo, cor, presa_activa, figura=DEFAULT_FIGURE):
    with conn.transaction():
        return inserir_objecto(conn, nome, id_tipo, cor, presa_activa, figura)


def criar_objecto_rapido(conn, choice, nome, cor):
    with conn.transaction():
        # Reutilizar pelo nome, preservando parâmetros e mobilidade.
        id_tipo, _ = obter_ou_criar_perfil(conn, choice)
        return inserir_objecto(conn, nome, id_tipo, cor, choice == "5", DEFAULT_FIGURE)


def alterar_objecto(conn, id_objecto, nome, id_tipo, cor, presa_activa):
    with conn.cursor() as cur:
        cur.execute("""
            UPDATE objecto_movel
            SET nome = %s, id_tipo_objecto = %s, cor = %s, presa_activa = %s
            WHERE id = %s RETURNING id
        """, (nome, id_tipo, cor, presa_activa, id_objecto))
        return cur.fetchone() is not None


def mostrar_objectos(rows):
    if not rows:
        print("Não existem objetos móveis.")
        return
    for id_objecto, nome, id_tipo, tipo, cor, presa, figura, estado, activo, perseguidor in rows:
        print(f"\nID {id_objecto} — {nome}")
        print(f"  Tipo: {tipo} (ID {id_tipo}) | Cor: {cor} | Papel: {'Perseguidor' if perseguidor else 'Presa'}")
        print(f"  Presa ativa: {'Sim' if presa else 'Não'}")
        print(f"  Figura: {figura}")
        print(f"  Estado cinemático: {estado} | Ativo: {'Sim' if activo else 'Não'}")


def ler_cor(default):
    while True:
        value = ler_input(f"Cor hexadecimal [{default}]: ").strip() or default
        if re.fullmatch(r"#[0-9A-Fa-f]{6}", value):
            return value.upper()
        print("Introduz uma cor no formato #RRGGBB.")


def ler_booleano(prompt, default=False):
    while True:
        value = ler_input(f"{prompt} [{'s' if default else 'n'}]: ").strip().lower()
        if not value:
            return default
        if value in ("s", "sim"):
            return True
        if value in ("n", "não", "nao"):
            return False
        print("Introduz s ou n.")


def escolher_tipo_objecto(conn, default=None):
    rows = listar_tipos_objecto(conn)
    if not rows:
        print("Cria primeiro um tipo de objeto móvel.")
        return None
    for row in rows:
        print(f"{row[0]} — {row[1]}")
    ids = {row[0] for row in rows}
    while True:
        raw = ler_input("ID do tipo" + (f" [{default}]" if default is not None else "")
                    + ": ").strip()
        try:
            value = default if not raw else int(raw)
            if value in ids:
                return value
        except ValueError:
            pass
        print("ID de tipo inválido.")


def menu_objectos(conn):
    while True:
        choice = choose("Objetos móveis", OBJECT_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_objectos(listar_objectos(conn))
            elif choice == "2":
                id_tipo = escolher_tipo_objecto(conn)
                if id_tipo is None:
                    continue
                nome = ler_nome("Nome: ")
                cor = ler_cor("#0000FF")
                presa = ler_booleano("Presa ativa")
                figura = ler_input("Figura WKT (Enter para triângulo predefinido): ").strip() or DEFAULT_FIGURE
                id_objecto = criar_objecto(conn, nome, id_tipo, cor, presa, figura)
                print(f"Objeto móvel criado: ID {id_objecto}.")
            elif choice in ("4", "5"):
                default = OBJECT_TYPE_PRESETS[choice][0]
                nome = ler_nome(f"Nome [{default}]: ", default=default)
                cor = ler_cor("#FF0000" if choice == "4" else "#00FF00")
                id_objecto = criar_objecto_rapido(conn, choice, nome, cor)
                print(f"Objeto móvel criado: ID {id_objecto}.")
            else:
                rows = listar_objectos(conn)
                mostrar_objectos(rows)
                if not rows:
                    continue
                raw = ler_input("ID a alterar: ").strip()
                try:
                    id_objecto = int(raw)
                except ValueError:
                    print("ID inválido.")
                    continue
                row = next((r for r in rows if r[0] == id_objecto), None)
                if row is None:
                    print("Objeto móvel inexistente.")
                    continue
                id_tipo = escolher_tipo_objecto(conn, row[2])
                if id_tipo is None:
                    continue
                nome = ler_nome(f"Nome [{row[1]}]: ", default=row[1])
                cor = ler_cor(row[4])
                presa = ler_booleano("Presa ativa", row[5])
                if alterar_objecto(conn, id_objecto, nome, id_tipo, cor, presa):
                    print("Objeto móvel alterado.")
                else:
                    print("Objeto móvel inexistente.")
        except ValueError as exc:
            print(str(exc))
        except OperacaoCancelada:
            print("Operação cancelada.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise


MOBILITY_OPTIONS = {
    "1": "Listar fatores de mobilidade",
    "2": "Definir ou alterar fator",
    "0": "Voltar",
}


def listar_mobilidade(conn):
    """Inclui combinações sem registo explícito, cujo fator efetivo é 1."""
    with conn.cursor() as cur:
        cur.execute("""
            SELECT tt.id, tt.nome, tm.id, tm.nome,
                   COALESCE(m.factor_mobilidade, 1.0), m.id_tipo_terreno IS NOT NULL
            FROM tipo_terreno tt
            CROSS JOIN tipo_objecto_movel tm
            LEFT JOIN mobilidade_terreno m
              ON m.id_tipo_terreno = tt.id AND m.id_tipo_objecto = tm.id
            ORDER BY tt.id, tm.id
        """)
        return cur.fetchall()


def definir_mobilidade(conn, id_terreno, id_tipo, factor):
    with conn.cursor() as cur:
        cur.execute("""
            INSERT INTO mobilidade_terreno
                (id_tipo_terreno, id_tipo_objecto, factor_mobilidade)
            VALUES (%s, %s, %s)
            ON CONFLICT (id_tipo_terreno, id_tipo_objecto)
            DO UPDATE SET factor_mobilidade = EXCLUDED.factor_mobilidade
        """, (id_terreno, id_tipo, factor))


def mostrar_mobilidade(rows):
    if not rows:
        print("Cria primeiro tipos de terreno e de objetos móveis.")
        return
    for id_terreno, terreno, id_tipo, tipo, factor, explicito in rows:
        origem = "definido" if explicito else "por omissão"
        print(f"{terreno} (ID {id_terreno}) | {tipo} (ID {id_tipo}) | {factor:.12g} ({origem})")


def escolher_tipo_terreno(conn):
    rows = listar_tipos_terreno(conn)
    if not rows:
        print("Cria primeiro um tipo de terreno.")
        return None
    mostrar_tipos_terreno(rows)
    ids = {row[0] for row in rows}
    while True:
        raw = ler_input("ID do tipo de terreno: ").strip()
        try:
            value = int(raw)
            if value in ids:
                return value
        except ValueError:
            pass
        print("ID de tipo de terreno inválido.")


def menu_mobilidade(conn):
    while True:
        choice = choose("Fatores de mobilidade", MOBILITY_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_mobilidade(listar_mobilidade(conn))
            else:
                id_terreno = escolher_tipo_terreno(conn)
                if id_terreno is None:
                    continue
                id_tipo = escolher_tipo_objecto(conn)
                if id_tipo is None:
                    continue
                rows = listar_mobilidade(conn)
                current = next((r[4] for r in rows
                                if r[0] == id_terreno and r[2] == id_tipo), 1.0)
                factor = ler_real(f"Fator de mobilidade [{current:.12g}]: ", default=current)
                definir_mobilidade(conn, id_terreno, id_tipo, factor)
                print("Fator de mobilidade definido.")
        except OperacaoCancelada:
            print("Operação cancelada.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise


PURSUIT_OPTIONS = {
    "1": "Listar",
    "2": "Criar associação",
    "3": "Alterar associação",
    "4": "Remover associação",
    "0": "Voltar",
}


def listar_perseguicoes(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT p.id_perseguidor, o.nome, p.id_alvo, a.nome,
                   p.boost_perseguicao, p.boost_fuga
            FROM perseguir p
            JOIN objecto_movel o ON o.id = p.id_perseguidor
            JOIN objecto_movel a ON a.id = p.id_alvo
            ORDER BY p.id_perseguidor
        """)
        return cur.fetchall()


def criar_perseguicao(conn, perseguidor, alvo, boost_p, boost_a):
    with conn.cursor() as cur:
        cur.execute("""
            INSERT INTO perseguir
                (id_perseguidor, id_alvo, boost_perseguicao, boost_fuga)
            VALUES (%s, %s, %s, %s)
        """, (perseguidor, alvo, boost_p, boost_a))


def alterar_perseguicao(conn, anterior, perseguidor, alvo, boost_p, boost_a):
    with conn.cursor() as cur:
        cur.execute("""
            UPDATE perseguir SET id_perseguidor = %s, id_alvo = %s,
                boost_perseguicao = %s, boost_fuga = %s
            WHERE id_perseguidor = %s RETURNING id_perseguidor
        """, (perseguidor, alvo, boost_p, boost_a, anterior))
        return cur.fetchone() is not None


def remover_perseguicao(conn, perseguidor):
    with conn.cursor() as cur:
        cur.execute("DELETE FROM perseguir WHERE id_perseguidor = %s RETURNING id_perseguidor",
                    (perseguidor,))
        return cur.fetchone() is not None


def mostrar_perseguicoes(rows):
    if not rows:
        print("Não existem associações de perseguição.")
    for p, nome_p, a, nome_a, bp, ba in rows:
        print(f"{nome_p} (ID {p}) -> {nome_a} (ID {a}) | "
              f"Boost perseguição: {bp:.12g} m/s² | Boost fuga: {ba:.12g} m/s²")


def escolher_id(rows, prompt, default=None):
    if not rows:
        print("Não existem opções disponíveis.")
        return None
    ids = {r[0] for r in rows}
    while True:
        raw = ler_input(prompt + (f" [{default}]" if default is not None else "")
                    + ": ").strip()
        try:
            value = default if not raw else int(raw)
            if value in ids:
                return value
        except ValueError:
            pass
        print("ID inválido.")


def ler_perseguicao(conn, rows, anterior=None):
    # Excluir os objetos já envolvidos noutras associações.
    ocupados = {i for r in rows if anterior is None or r[0] != anterior[0]
                for i in (r[0], r[2])}
    livres = [r for r in listar_objectos(conn) if r[0] not in ocupados]
    perseguidores = [r for r in livres if r[-1]]
    presas = [r for r in livres if not r[-1]]
    if not perseguidores or not presas:
        print("É necessário um perseguidor e uma presa disponíveis.")
        return None
    print("Perseguidores disponíveis:")
    for r in perseguidores:
        print(f"{r[0]} — {r[1]} ({r[3]})")
    p = escolher_id(perseguidores, "ID do perseguidor", anterior[0] if anterior else None)
    if p is None:
        return None
    print("Presas disponíveis:")
    for r in presas:
        print(f"{r[0]} — {r[1]} ({r[3]}) | Presa ativa: {'Sim' if r[5] else 'Não'}")
    a = escolher_id(presas, "ID do alvo",
                    anterior[2] if anterior and anterior[2] != p else None)
    if a is None:
        return None
    bp = anterior[4] if anterior else 4.0
    ba = anterior[5] if anterior else 2.0
    bp = ler_real(f"Boost perseguição (m/s²) [{bp}]: ", default=bp)
    ba = ler_real(f"Boost fuga (m/s²) [{ba}]: ", default=ba)
    return p, a, bp, ba


def menu_perseguicoes(conn):
    while True:
        choice = choose("Associações de perseguição", PURSUIT_OPTIONS)
        if choice == "0":
            return
        try:
            rows = listar_perseguicoes(conn)
            if choice == "1":
                mostrar_perseguicoes(rows)
            elif choice == "2":
                values = ler_perseguicao(conn, rows)
                if values is not None:
                    criar_perseguicao(conn, *values)
                    print("Associação criada.")
            else:
                mostrar_perseguicoes(rows)
                p = escolher_id(rows, "ID do perseguidor da associação")
                if p is None:
                    continue
                if choice == "3":
                    anterior = next(r for r in rows if r[0] == p)
                    values = ler_perseguicao(conn, rows, anterior)
                    if values is not None:
                        print("Associação alterada." if alterar_perseguicao(conn, p, *values)
                              else "Associação inexistente.")
                elif ler_booleano("Remover associação"):
                    print("Associação removida." if remover_perseguicao(conn, p)
                          else "Associação inexistente.")
        except OperacaoCancelada:
            print("Operação cancelada.")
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
        elif choice == "3":
            menu_objectos(conn)
        elif choice == "4":
            menu_mobilidade(conn)
        elif choice == "5":
            menu_perseguicoes(conn)
