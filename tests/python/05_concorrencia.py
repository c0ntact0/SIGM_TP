"""Testes de transações e concorrência através de sessões psql independentes."""
import os
import subprocess
import sys
import time
import tempfile

db = sys.argv[1]
if not db.startswith("sigm_tp_validacao"):
    raise SystemExit("Utilizar exclusivamente uma BD de validação.")
base = ["psql", "-X", "-d", db, "-v", "ON_ERROR_STOP=1",
        "-v", "VERBOSITY=verbose", "-Atq"]


def run(sql, expected=None):
    p = subprocess.run(base + ["-c", sql], capture_output=True, text=True, timeout=20)
    if expected is None:
        if p.returncode:
            raise RuntimeError(p.stderr)
    elif p.returncode == 0 or expected not in p.stderr:
        raise RuntimeError(f"Esperado SQLSTATE {expected}: {p.stderr}")
    return p.stdout.strip()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def wait_for(sql, message):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        if run(sql) == "t":
            return
        time.sleep(0.1)
    raise RuntimeError(message)


# O erro só deve ocorrer no COMMIT. A alteração válida anterior também reverte.
run("""
BEGIN;
UPDATE cinematica SET g_posicao=ST_MakePoint(99,99) WHERE id_objecto=-1;
INSERT INTO objecto_movel(id,nome,g_figura,cor,id_tipo_objecto)
SELECT -4,'__sem_cinematica',g_figura,cor,id_tipo_objecto
FROM objecto_movel WHERE id=-1;
COMMIT;
""", "23514")
require(run("SELECT NOT EXISTS (SELECT 1 FROM objecto_movel WHERE id=-4) "
            "AND ST_X(g_posicao)=0 FROM cinematica WHERE id_objecto=-1") == "t",
        "Transação inválida não foi integralmente revertida")
print("COMMIT inválido e atomicidade: OK", flush=True)

# A mantém a primeira associação sem COMMIT; B tenta criar uma incompatível.
# A espera de B é observada no servidor antes de libertar A.
tag = f"sigm_validacao_{os.getpid()}"
a_name, b_name = tag + "_a", tag + "_b"
with tempfile.TemporaryFile(mode="w+t") as log:
    a = subprocess.Popen(base, stdin=subprocess.PIPE, stdout=log, stderr=log,
                         text=True, env=dict(os.environ, PGAPPNAME=a_name))
    b = None
    try:
        a.stdin.write("BEGIN;\nINSERT INTO perseguir VALUES (-1,-2,1,1);\n")
        a.stdin.flush()
        wait_for(f"SELECT EXISTS (SELECT 1 FROM pg_stat_activity s "
                 f"JOIN pg_locks l ON l.pid=s.pid WHERE s.application_name='{a_name}' "
                 "AND s.state='idle in transaction' AND l.locktype='advisory' AND l.granted)",
                 "Sessão A não adquiriu o bloqueio")
        require(run("SELECT count(*) FROM perseguir") == "0",
                "Leitura externa observou dados ainda não confirmados")
        b = subprocess.Popen(base + ["-c", "INSERT INTO perseguir VALUES (-2,-3,1,1)"],
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                             env=dict(os.environ, PGAPPNAME=b_name))
        wait_for(f"SELECT EXISTS (SELECT 1 FROM pg_stat_activity s "
                 f"JOIN pg_locks l ON l.pid=s.pid WHERE s.application_name='{b_name}' "
                 "AND l.locktype='advisory' AND NOT l.granted)",
                 "Sessão B não aguardou o bloqueio")
        a.stdin.write("COMMIT;\n\\q\n")
        a.stdin.flush()
        require(a.wait(timeout=20) == 0, "Sessão A falhou")
        _, err = b.communicate(timeout=20)
        require(b.returncode != 0 and "23514" in err,
                f"Sessão B não rejeitou a associação incompatível: {err}")
        require(run("SELECT count(*)=1 AND bool_and(id_perseguidor=-1 AND id_alvo=-2) "
                    "FROM perseguir") == "t", "Estado final da perseguição inválido")
        print("Concorrência, visibilidade e exclusividade dos papéis: OK", flush=True)
    finally:
        for p in (a, b):
            if p is not None and p.poll() is None:
                p.kill()
                p.wait()
