"""Cálculo del estado de la licencia. Sin dependencias de Django."""
from datetime import date

GRACE_DAYS = 7
WARN_DAYS = 30
REMINDERS = (30, 15, 7, 3, 1)


def compute_status(expires_on, today, last_seen=None, grace_days=GRACE_DAYS):
    """Devuelve un dict con el estado.

    - Si el reloj del PC retrocedió (today < last_seen), se usa last_seen
      como fecha efectiva y se marca clock_rollback=True.
    - code: none | ok | expiring | grace | limited
    - allows_operation: False solo en 'limited'.
    """
    rollback = bool(last_seen and today < last_seen)
    effective = last_seen if rollback else today
    base = {"clock_rollback": rollback, "effective_today": effective}
    if expires_on is None:
        return {**base, "code": "none", "level": "warn", "days_left": None,
                "expires_on": None, "allows_operation": True,
                "message": "Esta instalación no tiene licencia activada."}
    n = (expires_on - effective).days
    if n > WARN_DAYS:
        code, level, ok = "ok", "ok", True
        msg = f"Tu licencia está al día. Vence el {expires_on:%d-%m-%Y}."
    elif n >= 0:
        code, level, ok = "expiring", "warn", True
        msg = ("Tu licencia vence hoy." if n == 0 else
               f"Tu licencia vence en {n} día{'s' if n != 1 else ''} ({expires_on:%d-%m-%Y}).")
    elif n >= -grace_days:
        left = grace_days + n
        code, level, ok = "grace", "bad", True
        msg = (f"Tu licencia venció hace {-n} día{'s' if n != -1 else ''}. "
               f"Quedan {left} día{'s' if left != 1 else ''} de gracia antes del modo limitado.")
    else:
        code, level, ok = "limited", "bad", False
        msg = "Tu licencia venció. Modo limitado: puedes consultar y exportar, pero no operar."
    return {**base, "code": code, "level": level, "days_left": n,
            "expires_on": expires_on, "allows_operation": ok, "message": msg}
