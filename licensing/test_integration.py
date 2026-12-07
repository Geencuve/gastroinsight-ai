"""Pruebas con Django (ejecutar con: python manage.py test licensing)."""
import tempfile
from datetime import date, timedelta
from pathlib import Path
from unittest import mock

from django.contrib.auth import get_user_model
from django.core.cache import cache
from django.core.management import call_command
from django.core.management.base import CommandError
from django.test import TestCase, override_settings

from licensing import services
from licensing.models import LicenseState
from licensing.test_core import make_keys, make_token
from licensing.tokens import LicenseError


class ServiceTests(TestCase):
    def setUp(self):
        cache.clear()
        self.key, self.pem = make_keys()
        self.ov = override_settings(LICENSING_ENABLED=True, LICENSING_PUBLIC_KEY_PEM=self.pem)
        self.ov.enable()
        self.addCleanup(self.ov.disable)
        self.loc = LicenseState.get().installation_code
        today = date.today()
        self.tok = lambda dias=30, **kw: make_token(
            self.key, loc=self.loc, emitida=today.isoformat(),
            vence=(today + timedelta(days=dias)).isoformat(), **kw)

    def test_desactivado_permite_todo(self):
        with override_settings(LICENSING_ENABLED=False):
            s = services.get_status()
        self.assertEqual(s["code"], "disabled")
        self.assertTrue(s["allows_operation"])

    def test_sin_licencia(self):
        self.assertEqual(services.get_status()["code"], "none")

    def test_activar_valida(self):
        st = services.activate(self.tok(40))
        self.assertEqual(st.plan, "Plan Salón")
        self.assertEqual(services.get_status()["code"], "ok")

    def test_rechaza_otro_local(self):
        with self.assertRaises(LicenseError):
            services.activate(make_token(self.key, loc="LOC-0000-0000", emitida=date.today().isoformat(),
                                         vence=(date.today() + timedelta(days=30)).isoformat()))

    def test_rechaza_licencia_no_mas_reciente(self):
        services.activate(self.tok(60))
        with self.assertRaises(LicenseError):
            services.activate(self.tok(30))

    def test_modo_limitado_y_renovacion(self):
        services.activate(self.tok(20))
        cache.clear()
        futuro = date.today() + timedelta(days=40)  # 20 días después de vencer
        with mock.patch("licensing.services.timezone.localdate", return_value=futuro):
            self.assertFalse(services.get_status()["allows_operation"])
        cache.clear()
        LicenseState.objects.filter(pk=1).update(last_seen_on=None)
        services.activate(self.tok(90))
        self.assertTrue(services.get_status()["allows_operation"])

    def test_retroceso_del_reloj_se_detecta(self):
        services.activate(self.tok(20))
        services.get_status()
        cache.clear()
        ayer = date.today() - timedelta(days=5)
        with mock.patch("licensing.services.timezone.localdate", return_value=ayer):
            self.assertTrue(services.get_status()["clock_rollback"])


class ViewAndCommandTests(TestCase):
    def setUp(self):
        cache.clear()
        self.key, self.pem = make_keys()

    def test_pagina_exige_login(self):
        r = self.client.get("/gestion/licencia/")
        self.assertEqual(r.status_code, 302)

    def test_pagina_prohibida_a_no_gestor(self):
        U = get_user_model()
        U.objects.create_user("garzon", password="x")
        self.client.login(username="garzon", password="x")
        with override_settings(LICENSING_ENABLED=True):
            self.assertEqual(self.client.get("/gestion/licencia/").status_code, 403)

    def test_comando_archivo_inexistente(self):
        with self.assertRaises(CommandError):
            call_command("activar_licencia", archivo="/no/existe.gi")

    def test_comando_activa(self):
        with override_settings(LICENSING_ENABLED=True, LICENSING_PUBLIC_KEY_PEM=self.pem):
            loc = LicenseState.get().installation_code
            hoy = date.today()
            tok = make_token(self.key, loc=loc, emitida=hoy.isoformat(),
                             vence=(hoy + timedelta(days=30)).isoformat())
            with tempfile.TemporaryDirectory() as d:
                f = Path(d) / "licencia.gi"
                f.write_text(tok)
                call_command("activar_licencia", archivo=str(f))
            self.assertEqual(LicenseState.get().plan, "Plan Salón")
