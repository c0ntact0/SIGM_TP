"""Consultas de execuções e estados históricos, sem alterar a simulação."""
import psycopg

from entrada import OperacaoCancelada
from menus import choose
from configuracao import escolher_id
from simulacao import estado_simulacao, mostrar_estado

HISTORY_OPTIONS = {
    "1": "Listar simulações",
    "2": "Consultar resultados de uma simulação",
    "3": "Consultar objetos capturados",
    "0": "Voltar",
}


def listar_simulacoes(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT id, inicio, fim, passo_temporal
            FROM simulacao ORDER BY id DESC
        """)
        return cur.fetchall()


def resultados_objectos(conn, id_simulacao):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT DISTINCT ON (h.id_objecto)
                h.id_objecto, o.nome, h.num_passo, h.instante,
                h.estado::text, h.activo, ST_AsText(h.g_posicao)
            FROM cinematica_hist h
            JOIN objecto_movel o ON o.id=h.id_objecto
            WHERE h.id_simulacao=%s
            ORDER BY h.id_objecto, h.num_passo DESC
        """, (id_simulacao,))
        return cur.fetchall()


def objectos_capturados(conn, id_simulacao):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT DISTINCT ON (h.id_objecto)
                h.id_objecto, o.nome, h.num_passo, h.instante,
                h.estado::text, ST_AsText(h.g_posicao)
            FROM cinematica_hist h
            JOIN objecto_movel o ON o.id=h.id_objecto
            WHERE h.id_simulacao=%s AND NOT h.activo
            ORDER BY h.id_objecto, h.num_passo
        """, (id_simulacao,))
        return cur.fetchall()


def mostrar_simulacoes(rows):
    if not rows:
        print("Não existem simulações.")
    for id_sim, inicio, fim, dt in rows:
        print(f"ID {id_sim} | Início: {inicio} | Fim: {fim or 'Ativa'} | dt={dt:.12g} s")


def mostrar_resultados(conn, id_simulacao):
    mostrar_estado(estado_simulacao(conn, id_simulacao))
    print("Último estado histórico de cada objeto:")
    for id_obj, nome, passo, instante, estado, activo, pos in resultados_objectos(conn, id_simulacao):
        print(f"  ID {id_obj} | {nome} | Passo {passo} | t={instante:.12g} s | "
              f"{estado} | {'Ativo' if activo else 'Capturado'} | {pos}")


def mostrar_capturas(conn, id_simulacao):
    rows = objectos_capturados(conn, id_simulacao)
    if not rows:
        print("Não existem objetos capturados nesta simulação.")
        return
    print("Objetos removidos por captura (perseguidores e alvos):")
    for id_obj, nome, passo, instante, estado, pos in rows:
        print(f"  ID {id_obj} | {nome} | Passo {passo} | t={instante:.12g} s | {estado} | {pos}")


def menu_historico(conn):
    while True:
        choice = choose("Histórico", HISTORY_OPTIONS)
        if choice == "0":
            return
        try:
            rows = listar_simulacoes(conn)
            mostrar_simulacoes(rows)
            if choice == "1" or not rows:
                continue
            id_sim = escolher_id(rows, "ID da simulação: ")
            if id_sim is None:
                continue
            if choice == "2":
                mostrar_resultados(conn, id_sim)
            else:
                mostrar_capturas(conn, id_sim)
        except OperacaoCancelada:
            print("Operação cancelada.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise
