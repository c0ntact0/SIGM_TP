"""Testes unitários do controlador de simulação."""
import io
from contextlib import redirect_stdout
from pathlib import Path
import sys
import unittest
from unittest.mock import MagicMock, patch

import psycopg

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))
import simulacao
from entrada import OperacaoCancelada, SairAplicacao


class TestSimulacao(unittest.TestCase):
    def test_passo_temporal(self):
        with patch("builtins.input", side_effect=["0", "-1", "nan", "inf", "abc", "0.2"]), redirect_stdout(io.StringIO()):
            self.assertEqual(simulacao.ler_passo_temporal(), 0.2)
        with patch("builtins.input", return_value=""):
            self.assertEqual(simulacao.ler_passo_temporal(), 0.1)
        for command, error in ((r"\c", OperacaoCancelada), (r"\q", SairAplicacao), (r"\s", SairAplicacao)):
            with patch("builtins.input", return_value=command):
                with self.assertRaises(error):
                    simulacao.ler_passo_temporal()

    def test_iniciar(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (7,)
        self.assertEqual(simulacao.iniciar_simulacao(conn, .1, [1, 2]), 7)
        conn.transaction.assert_called_once()
        self.assertIn("pg_advisory_xact_lock", cur.execute.call_args_list[0].args[0])
        self.assertIn("ST_Envelope(ST_Collect(g_terreno))", cur.execute.call_args.args[0])
        self.assertEqual(cur.execute.call_args.args[1], (.1, [1, 2]))

    def test_queries(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = None
        self.assertIsNone(simulacao.simulacao_activa(conn))
        self.assertIsNone(simulacao.ultima_simulacao(conn))
        cur.fetchone.return_value = (7,)
        self.assertEqual(simulacao.simulacao_activa(conn), 7)
        self.assertEqual(simulacao.ultima_simulacao(conn), 7)
        cur.fetchone.return_value = (12,)
        self.assertEqual(simulacao.avancar_simulacao(conn, 7), 12)
        cur.execute.assert_called_with("SELECT avancar_simulacao(%s)", (7,))
        cur.fetchone.return_value = (True,)
        self.assertTrue(simulacao.terminar_simulacao(conn, 7))
        cur.execute.assert_called_with("SELECT terminar_simulacao(%s)", (7,))
        row = (7, None, None, True, .1, 12, 1.2, 3, 1, 2)
        cur.fetchone.return_value = row
        self.assertEqual(simulacao.estado_simulacao(conn, 7), row)

    def test_cadencia(self):
        for elapsed, expected in ((.025, .075), (.15, 0)):
            conn = MagicMock()
            with patch("simulacao.simulacao_activa", side_effect=[7, 7, 7, None]), \
                 patch("simulacao.avancar_simulacao") as advance, \
                 patch("simulacao.estado_simulacao"), patch("simulacao.mostrar_estado"), \
                 patch("simulacao.terminar_simulacao") as stop, \
                 patch("simulacao.time.monotonic", side_effect=[0, 0, elapsed, elapsed, elapsed, elapsed]), \
                 patch("simulacao.time.sleep") as sleep, redirect_stdout(io.StringIO()):
                simulacao.executar_simulacao(conn, 7, .1)
            self.assertEqual(advance.call_count, 2)
            stop.assert_called_once_with(conn, 7)
            if expected:
                sleep.assert_called_once()
                self.assertAlmostEqual(sleep.call_args.args[0], expected)
            else:
                sleep.assert_not_called()

    def test_fim_automatico(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", side_effect=[7, None]), \
             patch("simulacao.avancar_simulacao") as advance, \
             patch("simulacao.estado_simulacao"), patch("simulacao.mostrar_estado"), \
             patch("simulacao.terminar_simulacao") as stop, \
             patch("simulacao.time.sleep") as sleep, redirect_stdout(io.StringIO()):
            simulacao.executar_simulacao(conn, 7, .1)
        advance.assert_called_once_with(conn, 7)
        stop.assert_called_once_with(conn, 7)
        sleep.assert_not_called()

    def test_interrupcao(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", return_value=7), \
             patch("simulacao.avancar_simulacao", side_effect=KeyboardInterrupt), \
             patch("simulacao.estado_simulacao"), patch("simulacao.mostrar_estado"), \
             patch("simulacao.terminar_simulacao") as stop, redirect_stdout(io.StringIO()):
            simulacao.executar_simulacao(conn, 7, .1)
        stop.assert_called_once_with(conn, 7)

    def test_erro_evolucao(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", return_value=7), \
             patch("simulacao.avancar_simulacao", side_effect=psycopg.errors.CheckViolation("erro")), \
             patch("simulacao.estado_simulacao"), patch("simulacao.mostrar_estado"), \
             patch("simulacao.terminar_simulacao") as stop, redirect_stdout(io.StringIO()):
            with self.assertRaises(psycopg.errors.CheckViolation):
                simulacao.executar_simulacao(conn, 7, .1)
        stop.assert_called_once_with(conn, 7)

    def test_grupos(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchall.return_value = [(1,"Gato",2,"Rato"),(3,"Livre",None,None)]
        self.assertEqual(simulacao.listar_grupos_participantes(conn), cur.fetchall.return_value)
        self.assertIn("UNION ALL", cur.execute.call_args.args[0])

    def test_seleccao(self):
        grupos = [(1,"Gato",2,"Rato"),(3,"Livre",None,None)]
        for inputs, expected in (([""],[1,2,3]),(["1"],[3]),(["2"],[1,2]),
                                 (["9","1,2","abc","2"],[1,2])):
            with patch("simulacao.listar_grupos_participantes", return_value=grupos), \
                 patch("builtins.input", side_effect=inputs), redirect_stdout(io.StringIO()):
                self.assertEqual(simulacao.seleccionar_participantes(MagicMock()), expected)

    def test_seleccao_vazia_cancelada(self):
        with patch("simulacao.listar_grupos_participantes", return_value=[]), redirect_stdout(io.StringIO()):
            self.assertIsNone(simulacao.seleccionar_participantes(MagicMock()))
        with patch("simulacao.listar_grupos_participantes", return_value=[(1,"Livre",None,None)]), \
             patch("builtins.input", return_value=r"\c"), redirect_stdout(io.StringIO()):
            with self.assertRaises(OperacaoCancelada):
                simulacao.seleccionar_participantes(MagicMock())

    def test_menu_inicio(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", return_value=None), \
             patch("simulacao.seleccionar_participantes", return_value=[1, 2]), \
             patch("simulacao.iniciar_simulacao", return_value=7) as start, \
             patch("simulacao.executar_simulacao") as run, \
             patch("builtins.input", side_effect=["1", r"\c", "1", "", "n", "1", "", "s", "0"]), \
             redirect_stdout(io.StringIO()):
            simulacao.menu_simulacao(conn)
        start.assert_called_once_with(conn, .1, [1, 2])
        run.assert_called_once_with(conn, 7, .1)

    def test_menu_activa(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", return_value=7), \
             patch("simulacao.iniciar_simulacao") as start, \
             patch("simulacao.estado_simulacao") as state, patch("simulacao.mostrar_estado"), \
             patch("simulacao.terminar_simulacao", return_value=True) as stop, \
             patch("builtins.input", side_effect=["1", "2", "3", "s", "0"]), redirect_stdout(io.StringIO()):
            simulacao.menu_simulacao(conn)
        start.assert_not_called()
        state.assert_called_once_with(conn, 7)
        stop.assert_called_once_with(conn, 7)

    def test_menu_ultima(self):
        conn = MagicMock()
        with patch("simulacao.simulacao_activa", return_value=None), \
             patch("simulacao.ultima_simulacao", return_value=7), \
             patch("simulacao.estado_simulacao") as state, patch("simulacao.mostrar_estado"), \
             patch("builtins.input", side_effect=["2", "0"]), redirect_stdout(io.StringIO()):
            simulacao.menu_simulacao(conn)
        state.assert_called_once_with(conn, 7)


if __name__ == "__main__":
    unittest.main()
