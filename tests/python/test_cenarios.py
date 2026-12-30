"""Testes unitários da gestão de cenários."""
import io
from contextlib import redirect_stdout
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, patch

import psycopg

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))
import cenarios


class TestCenarios(unittest.TestCase):
    def test_discovery(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            for name in ("02_b.sql", "01_a.sql", "README.md"):
                (root / name).touch()
            self.assertEqual([p.name for p in cenarios.listar_cenarios(root)],
                             ["01_a.sql", "02_b.sql"])

    def test_load(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.side_effect = [(False,), ("POLYGON((0 0,0 70,100 70,100 0,0 0))",)]
        with patch("cenarios.Path.read_text", return_value="INSERT INTO terreno SELECT ..."):
            self.assertTrue(cenarios.carregar_cenario(conn, "test.sql").startswith("POLYGON"))
        conn.transaction.assert_called_once()
        queries = [c.args[0] for c in cur.execute.call_args_list]
        self.assertIn("DELETE FROM terreno", queries)
        self.assertIn("INSERT INTO terreno SELECT ...", queries)
        self.assertTrue(any("validar_cobertura_espaco" in q for q in queries))
        conn.transaction.return_value.__exit__.assert_called_once_with(None, None, None)

    def test_active_simulation(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (True,)
        with patch("cenarios.Path.read_text", return_value="SELECT 1"):
            with self.assertRaises(ValueError):
                cenarios.carregar_cenario(conn, "test.sql")
        self.assertEqual(cur.execute.call_count, 2)

    def test_rollback(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (False,)
        cur.execute.side_effect = [None, None, None, None, psycopg.errors.CheckViolation("Cobertura inválida")]
        with patch("cenarios.Path.read_text", return_value="SELECT 1"):
            with self.assertRaises(psycopg.errors.CheckViolation):
                cenarios.carregar_cenario(conn, "test.sql")
        self.assertIs(conn.transaction.return_value.__exit__.call_args.args[0],
                      psycopg.errors.CheckViolation)

    def test_empty_space(self):
        conn = MagicMock()
        conn.cursor.return_value.__enter__.return_value.fetchone.return_value = (None,)
        self.assertIsNone(cenarios.obter_espaco(conn))

    def test_display(self):
        with patch("cenarios.consultar_cenario", return_value=(("POLYGON", 100, 70), [("planicie", 0, 1, 7000)])), \
             redirect_stdout(io.StringIO()) as out:
            cenarios.mostrar_cenario(MagicMock())
        self.assertIn("100 x 70 m", out.getvalue())
        self.assertIn("planicie", out.getvalue())

    def test_menu(self):
        conn = MagicMock()
        path = Path("01_planicie.sql")
        with patch("cenarios.listar_cenarios", return_value=[path]), \
             patch("cenarios.carregar_cenario", return_value="POLYGON") as load, \
             patch("builtins.input", side_effect=["2", "1", r"\c", "2", "1", "n", "2", "1", "s", "0"]), \
             redirect_stdout(io.StringIO()):
            cenarios.menu_cenarios(conn)
        load.assert_called_once_with(conn, path)


if __name__ == "__main__":
    unittest.main()
