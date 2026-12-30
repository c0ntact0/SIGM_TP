"""Preparação e consulta dos cenários espaciais."""
from pathlib import Path

import psycopg

from entrada import OperacaoCancelada
from menus import choose
from configuracao import ler_booleano

SCENARIO_DIR = Path(__file__).resolve().parents[2] / "cenarios"

SCENARIO_OPTIONS = {
    "1": "Consultar cenário atual",
    "2": "Carregar cenário",
    "0": "Voltar",
}


def listar_cenarios(directory=None):
    directory = SCENARIO_DIR if directory is None else Path(directory)
    return sorted(p for p in directory.glob("*.sql") if p.is_file())


def obter_espaco(conn):
    """WKT do retângulo envolvente; None se não existirem terrenos."""
    with conn.cursor() as cur:
        cur.execute("SELECT ST_AsText(ST_Envelope(ST_Collect(g_terreno))) FROM terreno")
        return cur.fetchone()[0]


def consultar_cenario(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT ST_AsText(ST_Envelope(ST_Collect(g_terreno))),
                   ST_XMax(ST_Extent(g_terreno))-ST_XMin(ST_Extent(g_terreno)),
                   ST_YMax(ST_Extent(g_terreno))-ST_YMin(ST_Extent(g_terreno))
            FROM terreno
        """)
        espaco = cur.fetchone()
        cur.execute("""
            SELECT tt.nome, tt.prioridade, count(*), sum(ST_Area(t.g_terreno))
            FROM terreno t JOIN tipo_terreno tt ON tt.id=t.id_tipo_terreno
            GROUP BY tt.id, tt.nome, tt.prioridade
            ORDER BY tt.prioridade, tt.id
        """)
        return espaco, cur.fetchall()


def carregar_cenario(conn, path):
    """Substituição atómica; os ficheiros SQL locais são código de confiança."""
    script = Path(path).read_text(encoding="utf-8")
    if not script.strip():
        raise ValueError("Ficheiro de cenário vazio.")
    with conn.transaction():
        with conn.cursor() as cur:
            cur.execute("SELECT pg_advisory_xact_lock(53471,1)")
            cur.execute("SELECT EXISTS (SELECT 1 FROM simulacao WHERE fim IS NULL)")
            if cur.fetchone()[0]:
                raise ValueError("Termina a simulação ativa antes de carregar um cenário.")
            cur.execute("DELETE FROM terreno")
            cur.execute(script)
            cur.execute("""
                SELECT validar_cobertura_espaco(ST_Envelope(ST_Collect(g_terreno)))
                FROM terreno
            """)
        return obter_espaco(conn)


def mostrar_cenario(conn):
    (wkt, largura, altura), rows = consultar_cenario(conn)
    if wkt is None:
        print("Não existem terrenos configurados.")
        return
    print(f"Espaço: {largura:.12g} x {altura:.12g} m")
    print(f"Geometria: {wkt}")
    print("Tipos de terreno (áreas geométricas, incluindo sobreposições):")
    for nome, prioridade, quantidade, area in rows:
        print(f"  {nome} | Prioridade {prioridade} | {quantidade} terreno(s) | {area:.12g} m²")


def menu_cenarios(conn):
    while True:
        choice = choose("Cenários", SCENARIO_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                mostrar_cenario(conn)
                continue
            paths = listar_cenarios()
            if not paths:
                print("Não existem ficheiros de cenário.")
                continue
            options = {str(i): p.stem.replace("_", " ") for i, p in enumerate(paths, 1)}
            options["0"] = "Voltar"
            selected = choose("Selecionar cenário", options)
            if selected == "0":
                continue
            path = paths[int(selected)-1]
            print("Os terrenos serão substituídos; as prioridades dos tipos utilizados poderão mudar.")
            if not ler_booleano("Carregar cenário"):
                continue
            espaco = carregar_cenario(conn, path)
            print(f"Cenário carregado: {path.stem}")
            print(f"Espaço: {espaco}")
        except OperacaoCancelada:
            print("Operação cancelada.")
        except (OSError, ValueError) as exc:
            print(f"Erro: {exc}")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise
