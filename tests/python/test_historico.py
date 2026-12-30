"""Testes unitários da consulta do histórico."""
import io
from contextlib import redirect_stdout
from pathlib import Path
import sys
import unittest
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))
import historico


class TestHistorico(unittest.TestCase):
    def test_listar(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchall.return_value = [(7, "inicio", "fim", .1)]
        self.assertEqual(historico.listar_simulacoes(conn), cur.fetchall.return_value)
        self.assertIn("ORDER BY id DESC", cur.execute.call_args.args[0])

    def test_resultados(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchall.return_value = [(1, "Livre", 20, 2., "vaguear", True, "POINT(1 2)")]
        self.assertEqual(historico.resultados_objectos(conn, 7), cur.fetchall.return_value)
        query, params = cur.execute.call_args.args
        self.assertEqual(params, (7,))
        self.assertIn("h.num_passo DESC", query)
        self.assertIn("h.id_simulacao=%s", query)

    def test_capturas(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchall.return_value = [(1, "Alvo", 10, 1., "fuga", "POINT(1 2)")]
        self.assertEqual(historico.objectos_capturados(conn, 7), cur.fetchall.return_value)
        query, params = cur.execute.call_args.args
        self.assertEqual(params, (7,))
        self.assertIn("NOT h.activo", query)

    def test_mostrar_resultados(self):
        with patch("historico.estado_simulacao", return_value=(7,None,None,False,.1,20,2.,2,1,1)), \
             patch("historico.resultados_objectos", return_value=[(1,"Livre",20,2.,"vaguear",True,"POINT(1 2)"), (2,"Alvo",10,1.,"fuga",False,"POINT(2 3)")]), \
             redirect_stdout(io.StringIO()) as out:
            historico.mostrar_resultados(MagicMock(), 7)
        self.assertIn("Passo 20", out.getvalue())
        self.assertIn("Capturado", out.getvalue())

    def test_sem_registos(self):
        with patch("historico.objectos_capturados", return_value=[]), redirect_stdout(io.StringIO()) as out:
            historico.mostrar_simulacoes([])
            historico.mostrar_capturas(MagicMock(), 7)
        self.assertIn("Não existem simulações", out.getvalue())
        self.assertIn("Não existem objetos capturados", out.getvalue())

    def test_menu(self):
        conn = MagicMock()
        with patch("historico.listar_simulacoes", return_value=[(7,"inicio","fim",.1),(6,"inicio","fim",.1)]), \
             patch("historico.mostrar_resultados") as results, \
             patch("historico.mostrar_capturas") as captures, \
             patch("builtins.input", side_effect=["1","2",r"\c","2","6","3","7","0"]), \
             redirect_stdout(io.StringIO()):
            historico.menu_historico(conn)
        results.assert_called_once_with(conn, 6)
        captures.assert_called_once_with(conn, 7)


if __name__ == "__main__":
    unittest.main()
