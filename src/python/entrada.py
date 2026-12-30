"""Comandos universais de entrada do CLI."""


class OperacaoCancelada(Exception):
    pass


class SairAplicacao(Exception):
    pass


def ler_input(prompt):
    value = input(prompt).strip()
    if value == r"\c":
        raise OperacaoCancelada()
    if value in (r"\q", r"\s"):
        raise SairAplicacao()
    return value
