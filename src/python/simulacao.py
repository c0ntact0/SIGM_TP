"""Controlo temporal do motor PostgreSQL, sem cálculos cinemáticos."""
import math
import time

import psycopg

from config import DEFAULT_TIME_STEP
from entrada import ler_input, OperacaoCancelada
from menus import choose
from configuracao import ler_booleano

SIMULATION_OPTIONS = {
    "1": "Iniciar simulação",
    "2": "Consultar estado da simulação",
    "3": "Terminar simulação ativa",
    "0": "Voltar",
}


def simulacao_activa(conn):
    with conn.cursor() as cur:
        cur.execute("SELECT id FROM simulacao WHERE fim IS NULL")
        row = cur.fetchone()
        return row[0] if row else None


def ultima_simulacao(conn):
    with conn.cursor() as cur:
        cur.execute("SELECT id FROM simulacao ORDER BY inicio DESC,id DESC LIMIT 1")
        row = cur.fetchone()
        return row[0] if row else None


def listar_grupos_participantes(conn):
    """Cada linha representa um par indivisível ou um objeto livre."""
    with conn.cursor() as cur:
        cur.execute("""
            SELECT p.id_perseguidor, o.nome, p.id_alvo, a.nome
            FROM perseguir p
            JOIN objecto_movel o ON o.id=p.id_perseguidor
            JOIN objecto_movel a ON a.id=p.id_alvo
            UNION ALL
            SELECT o.id, o.nome, NULL::integer, NULL::varchar
            FROM objecto_movel o
            WHERE NOT EXISTS (SELECT 1 FROM perseguir p
                WHERE o.id IN (p.id_perseguidor,p.id_alvo))
            ORDER BY 1
        """)
        return cur.fetchall()


def seleccionar_participantes(conn):
    grupos = listar_grupos_participantes(conn)
    if not grupos:
        print("Não existem objetos móveis.")
        return None
    print("Participantes disponíveis (todos selecionados por omissão):")
    for i, (id_obj, nome, id_alvo, alvo) in enumerate(grupos, 1):
        if id_alvo is None:
            print(f"  {i}. {nome} (ID {id_obj}) — livre")
        else:
            print(f"  {i}. {nome} (ID {id_obj}) -> {alvo} (ID {id_alvo})")
    while True:
        raw = ler_input("Grupos a excluir (números separados por vírgulas; Enter = nenhum): ")
        try:
            excluidos = {int(x.strip()) for x in raw.split(",")} if raw else set()
            if not excluidos <= set(range(1, len(grupos)+1)):
                raise ValueError
        except ValueError:
            print("Indica números de grupos válidos.")
            continue
        ids = sorted(id_obj for i, g in enumerate(grupos, 1) if i not in excluidos
                     for id_obj in (g[0], g[2]) if id_obj is not None)
        if not ids:
            print("Seleciona pelo menos um grupo.")
            continue
        print(f"Participantes selecionados: {len(ids)} (IDs: {', '.join(map(str, ids))})")
        return ids


def iniciar_simulacao(conn, dt, participantes=None):
    # Derivar o espaço persistente sob o mesmo bloqueio usado pelo motor.
    with conn.transaction():
        with conn.cursor() as cur:
            cur.execute("SELECT pg_advisory_xact_lock(53471,1)")
            cur.execute("""
                SELECT iniciar_simulacao(
                    ST_Envelope(ST_Collect(g_terreno)), %s, %s::integer[])
                FROM terreno
            """, (dt, participantes))
            return cur.fetchone()[0]


def avancar_simulacao(conn, id_simulacao):
    with conn.cursor() as cur:
        cur.execute("SELECT avancar_simulacao(%s)", (id_simulacao,))
        return cur.fetchone()[0]


def estado_simulacao(conn, id_simulacao):
    with conn.cursor() as cur:
        cur.execute("SELECT * FROM estado_simulacao(%s)", (id_simulacao,))
        return cur.fetchone()


def terminar_simulacao(conn, id_simulacao):
    with conn.cursor() as cur:
        cur.execute("SELECT terminar_simulacao(%s)", (id_simulacao,))
        return cur.fetchone()[0]


def ler_passo_temporal():
    while True:
        raw = ler_input(f"Passo temporal (s) [{DEFAULT_TIME_STEP}]: ")
        try:
            dt = float(raw) if raw else DEFAULT_TIME_STEP
            if math.isfinite(dt) and dt > 0:
                return dt
        except ValueError:
            pass
        print("Introduz um passo temporal finito e superior a zero.")


def mostrar_estado(row):
    if row is None:
        print("Não existe informação sobre a simulação.")
        return
    id_sim, inicio, fim, aberta, dt, passo, instante, total, activos, capturados = row
    print(f"Simulação {id_sim} | {'Ativa' if aberta else 'Terminada'} | "
          f"dt={dt:.12g} s | Passo {passo} | t={instante:.12g} s | "
          f"Ativos: {activos}/{total} | Capturados: {capturados}")


def executar_simulacao(conn, id_simulacao, dt):
    """Um passo por transação autocommit; Ctrl+C encerra a execução."""
    try:
        print("Simulação em execução. Ctrl+C para terminar.")
        mostrar_estado(estado_simulacao(conn, id_simulacao))
        ultima_actualizacao = time.monotonic()
        while simulacao_activa(conn) == id_simulacao:
            inicio = time.monotonic()
            avancar_simulacao(conn, id_simulacao)
            agora = time.monotonic()
            if agora - ultima_actualizacao >= 1.0:
                mostrar_estado(estado_simulacao(conn, id_simulacao))
                ultima_actualizacao = agora
            if simulacao_activa(conn) != id_simulacao:
                break
            espera = max(0.0, dt - (time.monotonic() - inicio))
            if espera:
                time.sleep(espera)
    except KeyboardInterrupt:
        print("\nInterrupção solicitada.")
    finally:
        # Também fechar após erro de evolução, se a ligação continuar utilizável.
        try:
            terminar_simulacao(conn, id_simulacao)
        except psycopg.Error as exc:
            print(f"Não foi possível encerrar a simulação {id_simulacao}: {exc}")
            raise
    mostrar_estado(estado_simulacao(conn, id_simulacao))


def menu_simulacao(conn):
    while True:
        choice = choose("Simulação", SIMULATION_OPTIONS)
        if choice == "0":
            return
        try:
            if choice == "1":
                if simulacao_activa(conn) is not None:
                    print("Já existe uma simulação ativa. Termina-a antes de iniciar outra.")
                    continue
                participantes = seleccionar_participantes(conn)
                if participantes is None:
                    continue
                dt = ler_passo_temporal()
                if not ler_booleano("Iniciar simulação"):
                    continue
                id_sim = iniciar_simulacao(conn, dt, participantes)
                executar_simulacao(conn, id_sim, dt)
            elif choice == "2":
                id_sim = simulacao_activa(conn)
                if id_sim is None:
                    id_sim = ultima_simulacao(conn)
                if id_sim is None:
                    print("Não existem simulações.")
                else:
                    mostrar_estado(estado_simulacao(conn, id_sim))
            else:
                id_sim = simulacao_activa(conn)
                if id_sim is None:
                    print("Não existe uma simulação ativa.")
                elif ler_booleano(f"Terminar simulação {id_sim}"):
                    if terminar_simulacao(conn, id_sim):
                        print("Simulação terminada.")
                    else:
                        print("A simulação já estava terminada.")
        except OperacaoCancelada:
            print("Operação cancelada.")
        except psycopg.Error as exc:
            print(f"Erro PostgreSQL: {exc.diag.message_primary or str(exc)}")
            if conn.closed or conn.broken:
                raise
