"""Pruebas del núcleo (sin Django): firma, formato, estados y reloj."""
import base64
import json
import unittest
from datetime import date, timedelta

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from licensing.status import compute_status
from licensing.tokens import LicenseError, verify_token

b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def make_keys():
    k = Ed25519PrivateKey.generate()
    pem = k.public_key().public_bytes(serialization.Encoding.PEM,
          serialization.PublicFormat.SubjectPublicKeyInfo).decode()
    return k, pem


def make_token(key, **over):
    p = {"v": 1, "loc": "LOC-AAAA-BBBB", "plan": "Plan Salón", "modalidad": "mensual",
         "emitida": "2026-12-05", "vence": "2027-01-04", **over}
    raw = json.dumps(p).encode()
    return f"{b64(raw)}.{b64(key.sign(raw))}"


class TokenTests(unittest.TestCase):
    def setUp(self):
        self.key, self.pem = make_keys()

    def test_valida(self):
        p = verify_token(make_token(self.key), self.pem)
        self.assertEqual(p["vence"], date(2027, 1, 4))

    def test_tolera_saltos_de_linea(self):
        t = make_token(self.key)
        self.assertEqual(verify_token(t[:20] + "\n" + t[20:] + "\n", self.pem)["loc"], "LOC-AAAA-BBBB")

    def test_payload_alterado(self):
        t = make_token(self.key)
        otro = make_token(self.key, vence="2099-01-01").split(".")[0]
        with self.assertRaises(LicenseError):
            verify_token(otro + "." + t.split(".")[1], self.pem)

    def test_firmada_con_otra_clave(self):
        otra, _ = make_keys()
        with self.assertRaises(LicenseError):
            verify_token(make_token(otra), self.pem)

    def test_formato_invalido(self):
        for bad in ("", "abc", "a.b.c", "!!!.???"):
            with self.assertRaises(LicenseError):
                verify_token(bad, self.pem)

    def test_sin_clave_publica(self):
        with self.assertRaises(LicenseError):
            verify_token(make_token(self.key), "")

    def test_fechas_inconsistentes(self):
        with self.assertRaises(LicenseError):
            verify_token(make_token(self.key, vence="2026-01-01"), self.pem)

    def test_campo_faltante(self):
        raw = json.dumps({"v": 1, "loc": "X"}).encode()
        with self.assertRaises(LicenseError):
            verify_token(f"{b64(raw)}.{b64(self.key.sign(raw))}", self.pem)


class StatusTests(unittest.TestCase):
    T = date(2026, 12, 5)

    def st(self, dias, **kw):
        return compute_status(self.T + timedelta(days=dias), self.T, **kw)

    def test_estados(self):
        for dias, code, op in [(45, "ok", True), (31, "ok", True), (30, "expiring", True),
                               (0, "expiring", True), (-1, "grace", True), (-7, "grace", True),
                               (-8, "limited", False)]:
            s = self.st(dias)
            self.assertEqual((s["code"], s["allows_operation"]), (code, op), dias)

    def test_sin_licencia(self):
        s = compute_status(None, self.T)
        self.assertEqual(s["code"], "none")
        self.assertTrue(s["allows_operation"])

    def test_retroceso_del_reloj(self):
        exp = self.T + timedelta(days=-9)  # ya vencida (limitada) hoy
        s = compute_status(exp, self.T - timedelta(days=10), last_seen=self.T)
        self.assertTrue(s["clock_rollback"])
        self.assertEqual(s["code"], "limited")  # no se "revive" retrocediendo el reloj

    def test_sin_retroceso(self):
        self.assertFalse(self.st(10, last_seen=self.T - timedelta(days=1))["clock_rollback"])


if __name__ == "__main__":
    unittest.main()
