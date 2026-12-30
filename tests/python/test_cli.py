"""Testes unitários sem ligação real ao PostgreSQL."""
import io
import math
import os
from pathlib import Path
import sys
import unittest
from contextlib import redirect_stdout, redirect_stderr
from unittest.mock import MagicMock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))

import psycopg
import config
import database
import menus
import main
import configuracao


class TestCLI(unittest.TestCase):
    def test_default_database(self):
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(config.connection_options()["dbname"], "sigm_tp")

    def test_environment_database(self):
        with patch.dict(os.environ, {"PGDATABASE": "sigm_tp_dp"}):
            self.assertEqual(config.connection_options()["dbname"], "sigm_tp_dp")

    def test_connect(self):
        with patch("database.psycopg.connect") as connect:
            with patch.dict(os.environ, {"PGDATABASE": "sigm_tp_dp"}):
                self.assertIs(database.connect(), connect.return_value)
            connect.assert_called_once_with(
                dbname="sigm_tp_dp", connect_timeout=5,
                application_name="SIGM_TP", autocommit=True)

    def test_configure_connection_defaults(self):
        with patch.dict(os.environ, {"PGDATABASE": "sigm_tp_dp", "PGUSER": "aluno"}, clear=True), \
             patch("builtins.input", side_effect=["", ""]), redirect_stdout(io.StringIO()):
            options = config.configure_connection()
        self.assertEqual(options["dbname"], "sigm_tp_dp")
        self.assertEqual(options["user"], "aluno")

    def test_configure_connection_override(self):
        with patch.dict(os.environ, {"PGUSER": "original"}, clear=True), \
             patch("builtins.input", side_effect=["outra_bd", "outro_user"]), redirect_stdout(io.StringIO()):
            options = config.configure_connection()
        self.assertEqual(options["dbname"], "outra_bd")
        self.assertEqual(options["user"], "outro_user")
        with patch("database.psycopg.connect") as connect:
            database.connect(options)
            connect.assert_called_once_with(**options, autocommit=True)

    def test_configure_connection_native_user(self):
        with patch.dict(os.environ, {}, clear=True), \
             patch("builtins.input", side_effect=["", ""]), redirect_stdout(io.StringIO()):
            options = config.configure_connection()
        self.assertNotIn("user", options)

    def test_invalid_option(self):
        with patch("builtins.input", side_effect=["x", " 0 "]), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(menus.choose("Teste", {"0": "Sair"}), "0")
        self.assertIn("Opção inválida", out.getvalue())

    def test_navigation(self):
        conn = MagicMock()
        with patch("builtins.input", side_effect=["1", "0", "2", "5", "1", "2", "0", "0"]), \
             patch("menus.connection_info", return_value=("db", "aluno", "16", "3")) as info, \
             patch("menus.relation_counts", return_value=[("simulacao", 4)]) as counts, \
             redirect_stdout(io.StringIO()) as out:
            menus.main_menu(conn)
        info.assert_called_once_with(conn)
        counts.assert_called_once_with(conn)
        self.assertIn("funcionalidade por implementar", out.getvalue())
        self.assertIn("Base de dados: db", out.getvalue())
        self.assertIn("simulacao", out.getvalue())

    def test_terrain_queries(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchall.return_value = [(1, "planicie", 0)]
        self.assertEqual(configuracao.listar_tipos_terreno(conn), [(1, "planicie", 0)])
        cur.fetchone.return_value = (2,)
        self.assertEqual(configuracao.criar_tipo_terreno(conn, "rio", 2), 2)
        cur.execute.assert_called_with(
            "INSERT INTO tipo_terreno (nome, prioridade) VALUES (%s, %s) RETURNING id",
            ("rio", 2))
        self.assertTrue(configuracao.alterar_tipo_terreno(conn, 2, "rio", 3))
        cur.execute.assert_called_with(
            "UPDATE tipo_terreno SET nome = %s, prioridade = %s WHERE id = %s RETURNING id",
            ("rio", 3, 2))
        cur.fetchone.return_value = None
        self.assertFalse(configuracao.alterar_tipo_terreno(conn, 99, "rio", 3))

    def test_terrain_menu(self):
        conn = MagicMock()
        with patch("builtins.input", side_effect=["1", "2", "", "rio", "-1", "2", "3", "2", "", "3", "0"]), \
             patch("configuracao.listar_tipos_terreno", return_value=[(2, "rio", 2)]), \
             patch("configuracao.criar_tipo_terreno", return_value=2) as create, \
             patch("configuracao.alterar_tipo_terreno", return_value=True) as update, \
             redirect_stdout(io.StringIO()) as out:
            configuracao.menu_tipos_terreno(conn)
        create.assert_called_once_with(conn, "rio", 2)
        update.assert_called_once_with(conn, 2, "rio", 3)
        self.assertIn("O nome não pode estar vazio", out.getvalue())
        self.assertIn("Introduz um número inteiro válido", out.getvalue())

    def test_terrain_cancel_update(self):
        conn = MagicMock()
        with patch("builtins.input", side_effect=["3", r"\c", "0"]), \
             patch("configuracao.listar_tipos_terreno", return_value=[(1, "planicie", 0)]), \
             patch("configuracao.alterar_tipo_terreno") as update, redirect_stdout(io.StringIO()):
            configuracao.menu_tipos_terreno(conn)
        update.assert_not_called()

    def test_terrain_database_error(self):
        conn = MagicMock()
        conn.closed = False
        conn.broken = False
        with patch("builtins.input", side_effect=["2", "rio", "", "0"]), \
             patch("configuracao.criar_tipo_terreno", side_effect=psycopg.errors.UniqueViolation("Nome duplicado")), \
             redirect_stdout(io.StringIO()) as out:
            configuracao.menu_tipos_terreno(conn)
        self.assertIn("Nome duplicado", out.getvalue())

    def test_object_type_queries(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        values = ("Tipo B", 10., 5., 2., 1., 100., 6., 100., 2., 3., False)
        cur.fetchall.return_value = [(2, *values)]
        self.assertEqual(configuracao.listar_tipos_objecto(conn), [(2, *values)])
        cur.fetchone.return_value = (2,)
        self.assertEqual(configuracao.criar_tipo_objecto(conn, values), 2)
        query, params = cur.execute.call_args.args
        self.assertEqual(query.count("%s"), 11)
        self.assertEqual(params, values)
        self.assertTrue(configuracao.alterar_tipo_objecto(conn, 2, values))
        query, params = cur.execute.call_args.args
        self.assertEqual(query.count("%s"), 12)
        self.assertEqual(params, (*values, 2))
        cur.fetchone.return_value = None
        self.assertFalse(configuracao.alterar_tipo_objecto(conn, 2, values))

    def test_object_type_form(self):
        with patch("builtins.input", side_effect=["Tipo B", "10", "5", "90", "180",
                   "100", "361", "360", "100", "6", "2", "11", "3", ""]), redirect_stdout(io.StringIO()):
            values = configuracao.ler_tipo_objecto()
        self.assertEqual(values, ("Tipo B", 10., 5., math.pi / 2, math.pi, 100., 2 * math.pi, 100., 2., 3., False))
        with patch("builtins.input", side_effect=[""] * 11):
            self.assertEqual(configuracao.ler_tipo_objecto((2, *values)), values)

    def test_object_type_presets(self):
        conn = MagicMock()
        p = configuracao.OBJECT_TYPE_PRESETS["4"]
        a = configuracao.OBJECT_TYPE_PRESETS["5"]
        self.assertGreater(p[1], a[1])
        self.assertGreater(p[2], a[2])
        for values in (p, a):
            self.assertAlmostEqual(values[6], math.radians(120))
            self.assertLessEqual(values[8], values[2])
            self.assertLessEqual(values[9], values[1])
        with patch("builtins.input", side_effect=["4", "", "5", "Presa rápida", "0"]), \
             patch("configuracao.listar_tipos_objecto", return_value=[]), \
             patch("configuracao.criar_tipo_objecto", return_value=2) as create, \
             redirect_stdout(io.StringIO()):
            configuracao.menu_tipos_objecto(conn)
        self.assertEqual([call.args for call in create.call_args_list], [(conn, p), (conn, ("Presa rápida", *a[1:]))])

    def test_existing_profile_menu(self):
        conn = MagicMock()
        p = configuracao.OBJECT_TYPE_PRESETS["4"]
        modified = (9, p[0], 11., *p[2:])
        with patch("builtins.input", side_effect=["4", "", "Perseguidor", r"\c", "0"]), \
             patch("configuracao.listar_tipos_objecto", return_value=[modified]), \
             patch("configuracao.criar_tipo_objecto") as create, \
             redirect_stdout(io.StringIO()) as out:
            configuracao.menu_tipos_objecto(conn)
        create.assert_not_called()
        self.assertIn("Já existe um tipo com esse nome.", out.getvalue())

    def test_object_type_display_degrees(self):
        values = ("Tipo B", 10., 5., math.pi / 2, math.pi, 100., 2 * math.pi, 100., 2., 3., False)
        with redirect_stdout(io.StringIO()) as out:
            configuracao.mostrar_tipos_objecto([(2, *values)])
        self.assertIn("Velocidade angular máxima (°/s): 90", out.getvalue())
        self.assertIn("Aceleração angular máxima (°/s²): 180", out.getvalue())
        self.assertIn("Abertura total do campo de visão (°): 360", out.getvalue())

    def test_real_input(self):
        with patch("builtins.input", side_effect=["nan", "inf", "-1", "abc", "2.5"]), redirect_stdout(io.StringIO()):
            self.assertEqual(configuracao.ler_real("Valor: "), 2.5)
        with patch("builtins.input", side_effect=["", "1"] ), redirect_stdout(io.StringIO()):
            self.assertEqual(configuracao.ler_real("Valor: ", default=3, maximo=2), 1.)

    def test_object_type_menu(self):
        conn = MagicMock()
        values = ("Tipo B", 10., 5., 2., 1., 100., 6., 100., 2., 3., False)
        with patch("builtins.input", side_effect=["2", "Tipo B", "Tipo C", "3", "2", "", "3", "", "1", "0"]), \
             patch("configuracao.ler_tipo_objecto", side_effect=[("Tipo C", *values[1:]), values]) as form, \
             patch("configuracao.listar_tipos_objecto", return_value=[(2, *values)]), \
             patch("configuracao.criar_tipo_objecto", return_value=2) as create, \
             patch("configuracao.alterar_tipo_objecto", return_value=True) as update, \
             redirect_stdout(io.StringIO()):
            configuracao.menu_tipos_objecto(conn)
        create.assert_called_once_with(conn, ("Tipo C", *values[1:]))
        self.assertEqual(form.call_args_list[0].kwargs, {"nome": "Tipo C"})
        update.assert_called_once_with(conn, 2, values)

    def test_create_object_transaction(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (7,)
        self.assertEqual(configuracao.criar_objecto(conn, "Livre", 2, "#0000FF", False), 7)
        conn.transaction.assert_called_once_with()
        conn.transaction.return_value.__exit__.assert_called_once_with(None, None, None)
        first, second = cur.execute.call_args_list
        self.assertIn("INSERT INTO objecto_movel", first.args[0])
        self.assertEqual(first.args[1], ("Livre", 2, "#0000FF", False, configuracao.DEFAULT_FIGURE))
        self.assertIn("INSERT INTO cinematica", second.args[0])
        self.assertEqual(second.args[1], (7,))

    def test_create_object_failure(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (7,)
        cur.execute.side_effect = [None, psycopg.errors.CheckViolation("Cinemática inválida")]
        with self.assertRaises(psycopg.errors.CheckViolation):
            configuracao.criar_objecto(conn, "Livre", 2, "#0000FF", False)
        self.assertIs(conn.transaction.return_value.__exit__.call_args.args[0],
                      psycopg.errors.CheckViolation)

    def test_quick_object_profiles(self):
        conn = MagicMock()
        p = configuracao.OBJECT_TYPE_PRESETS["4"]
        a = configuracao.OBJECT_TYPE_PRESETS["5"]
        with patch("configuracao.listar_tipos_objecto", return_value=[(3, p[0], 11., *p[2:])]), \
             patch("configuracao.criar_tipo_objecto", return_value=4) as create, \
             patch("configuracao.inserir_objecto", return_value=8) as insert:
            self.assertEqual(configuracao.criar_objecto_rapido(conn, "4", "P1", "#FF0000"), 8)
            create.assert_not_called()
            insert.assert_called_with(conn, "P1", 3, "#FF0000", False, configuracao.DEFAULT_FIGURE)
            configuracao.criar_objecto_rapido(conn, "5", "A1", "#00FF00")
            create.assert_called_once_with(conn, a)
            insert.assert_called_with(conn, "A1", 4, "#00FF00", True, configuracao.DEFAULT_FIGURE)
        self.assertEqual(conn.transaction.call_count, 2)

    def test_object_update(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (7,)
        self.assertTrue(configuracao.alterar_objecto(conn, 7, "Novo", 2, "#ABCDEF", True))
        self.assertEqual(cur.execute.call_args.args[1], ("Novo", 2, "#ABCDEF", True, 7))
        self.assertNotIn("g_figura", cur.execute.call_args.args[0])
        cur.fetchone.return_value = None
        self.assertFalse(configuracao.alterar_objecto(conn, 7, "Novo", 2, "#ABCDEF", True))

    def test_object_menu(self):
        conn = MagicMock()
        row = (7, "Livre", 2, "Tipo B", "#0000FF", False, configuracao.DEFAULT_FIGURE, "vaguear", True, False)
        with patch("builtins.input", side_effect=["2", "Livre", "azul", "", "", "", "4", "", "", "5", "", "", "3", "7", "", "", "s", "1", "0"]), \
             patch("configuracao.escolher_tipo_objecto", return_value=2), \
             patch("configuracao.listar_objectos", return_value=[row]), \
             patch("configuracao.criar_objecto", return_value=7) as create, \
             patch("configuracao.criar_objecto_rapido", return_value=8) as quick, \
             patch("configuracao.alterar_objecto", return_value=True) as update, \
             redirect_stdout(io.StringIO()):
            configuracao.menu_objectos(conn)
        create.assert_called_once_with(conn, "Livre", 2, "#0000FF", False, configuracao.DEFAULT_FIGURE)
        self.assertEqual([call.args for call in quick.call_args_list],
                         [(conn, "4", "Perseguidor", "#FF0000"), (conn, "5", "Presa", "#00FF00")])
        update.assert_called_once_with(conn, 7, "Livre", 2, "#0000FF", True)

    def test_mobility_queries(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        rows = [(1, "planicie", 2, "Presa", 1., False),
                (2, "floresta", 2, "Presa", .5, True)]
        cur.fetchall.return_value = rows
        self.assertEqual(configuracao.listar_mobilidade(conn), rows)
        self.assertIn("CROSS JOIN", cur.execute.call_args.args[0])
        self.assertIn("LEFT JOIN", cur.execute.call_args.args[0])
        configuracao.definir_mobilidade(conn, 2, 2, .75)
        self.assertIn("ON CONFLICT (id_tipo_terreno, id_tipo_objecto)", cur.execute.call_args.args[0])
        self.assertEqual(cur.execute.call_args.args[1], (2, 2, .75))

    def test_mobility_menu(self):
        conn = MagicMock()
        rows = [(2, "floresta", 3, "Perseguidor", .5, True)]
        with patch("builtins.input", side_effect=["1", "2", "-1", ".75", "2", "", "0"]), \
             patch("configuracao.listar_mobilidade", return_value=rows), \
             patch("configuracao.escolher_tipo_terreno", return_value=2), \
             patch("configuracao.escolher_tipo_objecto", return_value=3), \
             patch("configuracao.definir_mobilidade") as define, redirect_stdout(io.StringIO()):
            configuracao.menu_mobilidade(conn)
        self.assertEqual([call.args for call in define.call_args_list],
                         [(conn, 2, 3, .75), (conn, 2, 3, .5)])

    def test_mobility_cancel(self):
        conn = MagicMock()
        with patch("builtins.input", side_effect=["2", "2", "0"]), \
             patch("configuracao.escolher_tipo_terreno", side_effect=[None, 2]), \
             patch("configuracao.escolher_tipo_objecto", return_value=None), \
             patch("configuracao.definir_mobilidade") as define:
            configuracao.menu_mobilidade(conn)
        define.assert_not_called()

    def test_mobility_display(self):
        with redirect_stdout(io.StringIO()) as out:
            configuracao.mostrar_mobilidade([(1, "planicie", 2, "Presa", 1., False),
                                             (2, "floresta", 2, "Presa", .5, True)])
        self.assertIn("1 (por omissão)", out.getvalue())
        self.assertIn("0.5 (definido)", out.getvalue())

    def test_clone_profile(self):
        conn = MagicMock()
        p = configuracao.OBJECT_TYPE_PRESETS["4"]
        with patch("builtins.input", side_effect=["6", "Perseguidor", "Novo", "6", r"\c", "0"]), \
             patch("configuracao.escolher_tipo_objecto", return_value=9), \
             patch("configuracao.listar_tipos_objecto", return_value=[(9, *p)]), \
             patch("configuracao.criar_tipo_objecto", return_value=10) as create, redirect_stdout(io.StringIO()):
            configuracao.menu_tipos_objecto(conn)
        create.assert_called_once_with(conn, ("Novo", *p[1:]))

    def test_universal_commands(self):
        from entrada import ler_input, OperacaoCancelada, SairAplicacao
        for command, error in ((r"\c", OperacaoCancelada), (r"\q", SairAplicacao), (r"\s", SairAplicacao)):
            with patch("builtins.input", return_value=command):
                with self.assertRaises(error):
                    ler_input("Valor: ")
        with patch("builtins.input", side_effect=["2", "rio", r"\c", "0"]), \
             patch("configuracao.criar_tipo_terreno") as create, redirect_stdout(io.StringIO()):
            configuracao.menu_tipos_terreno(MagicMock())
        create.assert_not_called()

    def test_pursuit_queries(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        rows = [(1, "P", 2, "A", 4., 2.)]
        cur.fetchall.return_value = rows
        self.assertEqual(configuracao.listar_perseguicoes(conn), rows)
        configuracao.criar_perseguicao(conn, 1, 2, 4., 2.)
        self.assertEqual(cur.execute.call_args.args[1], (1, 2, 4., 2.))
        cur.fetchone.return_value = (1,)
        self.assertTrue(configuracao.alterar_perseguicao(conn, 1, 2, 1, 3., 1.))
        self.assertEqual(cur.execute.call_args.args[1], (2, 1, 3., 1., 1))
        self.assertTrue(configuracao.remover_perseguicao(conn, 1))
        self.assertEqual(cur.execute.call_args.args[1], (1,))

    def test_pursuit_form(self):
        conn = MagicMock()
        objects = [(i, str(i), 1, "Tipo", "#000000", True, "", "vaguear", True, i % 2 == 1) for i in range(1, 5)]
        with patch("configuracao.listar_objectos", return_value=objects), \
             patch("builtins.input", side_effect=["1", "3", "3", "4", "", ""]), redirect_stdout(io.StringIO()):
            self.assertEqual(configuracao.ler_perseguicao(conn, [(1, "1", 2, "2", 4., 2.)]), (3, 4, 4., 2.))

    def test_pursuit_menu(self):
        conn = MagicMock()
        rows = [(1, "P", 2, "A", 4., 2.)]
        with patch("builtins.input", side_effect=["1", "2", "3", "1", "4", "1", "n", "4", "1", "s", "0"]), \
             patch("configuracao.listar_perseguicoes", return_value=rows), \
             patch("configuracao.ler_perseguicao", return_value=(1, 2, 4., 2.)), \
             patch("configuracao.criar_perseguicao") as create, \
             patch("configuracao.alterar_perseguicao", return_value=True) as update, \
             patch("configuracao.remover_perseguicao", return_value=True) as remove, redirect_stdout(io.StringIO()):
            configuracao.menu_perseguicoes(conn)
        create.assert_called_once_with(conn, 1, 2, 4., 2.)
        update.assert_called_once_with(conn, 1, 1, 2, 4., 2.)
        remove.assert_called_once_with(conn, 1)

    def test_relation_counts(self):
        conn = MagicMock()
        cur = conn.cursor.return_value.__enter__.return_value
        cur.fetchone.return_value = (2,)
        self.assertEqual(list(database.relation_counts(conn)),
                         [(name, 2) for name in database.RELATIONS])
        self.assertEqual(cur.execute.call_count, len(database.RELATIONS))

    def test_main_closes_connection(self):
        with patch("main.configure_connection", return_value={"dbname": "db"}), \
             patch("main.connect") as connect, \
             patch("main.connection_info", return_value=("db", "aluno", "16", "3")), \
             patch("main.main_menu"), redirect_stdout(io.StringIO()):
            self.assertEqual(main.main(), 0)
        connect.return_value.__exit__.assert_called_once()

    def test_interrupt_closes_connection(self):
        with patch("main.configure_connection", return_value={"dbname": "db"}), \
             patch("main.connect") as connect, \
             patch("main.connection_info", return_value=("db", "aluno", "16", "3")), \
             patch("main.main_menu", side_effect=KeyboardInterrupt), redirect_stdout(io.StringIO()):
            self.assertEqual(main.main(), 0)
        connect.return_value.__exit__.assert_called_once()

    def test_exit_commands_close_connection(self):
        for command in (r"\q", r"\s"):
            with patch("main.configure_connection", return_value={"dbname": "db"}), \
                 patch("main.connect") as connect, \
                 patch("main.connection_info", return_value=("db", "aluno", "16", "3")), \
                 patch("builtins.input", side_effect=["1", "1", "2", "rio", command]), \
                 patch("configuracao.criar_tipo_terreno") as create, redirect_stdout(io.StringIO()):
                self.assertEqual(main.main(), 0)
            create.assert_not_called()
            connect.return_value.__exit__.assert_called_once()

    def test_connection_failure(self):
        with patch("main.configure_connection", return_value={"dbname": "db"}), \
             patch("main.connect", side_effect=psycopg.OperationalError("Ligação indisponível")), \
             redirect_stderr(io.StringIO()) as err:
            self.assertEqual(main.main(), 1)
        self.assertIn("Ligação indisponível", err.getvalue())


if __name__ == "__main__":
    unittest.main()
