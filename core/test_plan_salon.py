"""Edición Salón (GI_PLAN=salon): sin visión artificial, con el resto de la operación."""
import json
from unittest import mock

from django.contrib.auth.models import User
from django.core.cache import cache
from django.test import TestCase, override_settings

from ai_vision.models import DetectionEvent
from authentication.models import Profile
from cameras.models import Camera
from operations.api import new_key
from operations.models import ApiKey, RestaurantTable
from privacy.models import PrivacyPolicy, ProcessingAuthorization
from venues.models import Venue


class _Base(TestCase):
    def setUp(self):
        cache.clear()
        self.venue = Venue.objects.create(name="Local Plan")
        self.table = RestaurantTable.objects.create(venue=self.venue, code="T07", capacity=4)
        self.camera = Camera.objects.create(venue=self.venue, name="Camara plan", source="0", table=self.table)

    def _user(self, role, name):
        user = User.objects.create_user(name, password="Clave#Segura2026")
        profile, _ = Profile.objects.get_or_create(user=user)
        profile.role = role
        profile.save()
        profile.venues.add(self.venue)
        return user


@override_settings(GI_PLAN="salon")
class PlanSalonTests(_Base):
    def test_rutas_de_vision_responden_403_y_no_500(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_salon"))
        for url in ("/ai/monitor/", "/ai/sessions/", "/vision/", "/vision/como-funciona/"):
            r = self.client.get(url)
            self.assertEqual(r.status_code, 403, url)
            self.assertContains(r, "Plan Completo", status_code=403)

    def test_rutas_de_vision_responden_json_en_ajax(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_json"))
        r = self.client.get("/vision/camaras/datos/", HTTP_ACCEPT="application/json")
        self.assertEqual(r.status_code, 403)
        self.assertIn("Plan Completo", r.json()["detail"])

    def test_menu_sin_vision_ia(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_menu"))
        r = self.client.get("/gestion/")
        self.assertEqual(r.status_code, 200)
        self.assertNotContains(r, 'href="/vision/"')
        self.assertNotContains(r, "vision_ui.js")

    def test_supervisor_y_journey_responden_200(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_sup"))
        for url in ("/supervisor/", "/supervisor/journey/"):
            self.assertEqual(self.client.get(url).status_code, 200, url)

    def test_telemetria_responde_403_aunque_haya_autorizacion_vigente(self):
        admin = self._user(Profile.Role.VENUE_ADMIN, "adm_tel")
        policy = PrivacyPolicy.objects.create(venue=self.venue, purpose="Indicadores agregados por mesa", processing_enabled=True)
        ProcessingAuthorization.objects.create(privacy_policy=policy, source_description="Salon principal")
        raw, _prefix, key_hash = new_key()
        ApiKey.objects.create(venue=self.venue, name="prueba", key_hash=key_hash, created_by=admin)
        body = {"camara": self.camera.pk, "rostros": 2, "ibe": 0.4, "atencion": 0.1}
        r = self.client.post("/api/v1/telemetria/", json.dumps(body), content_type="application/json",
                             HTTP_AUTHORIZATION=f"Bearer {raw}")
        self.assertEqual(r.status_code, 403)
        self.assertIn("Plan Completo", r.json()["error"])
        self.assertEqual(DetectionEvent.objects.count(), 0)

    def test_sazon_no_ofrece_chips_de_camara(self):
        from assistant_chat.catalog import STAFF_SUGGESTIONS, visible_suggestions

        intents = {s["intent"] for s in visible_suggestions(STAFF_SUGGESTIONS)}
        self.assertFalse(intents & {"camera_metrics", "camera_status", "expressions", "live_status"})
        self.assertIn("floor_status", intents)

    def test_sazon_responde_plan_completo_si_preguntan_por_camaras(self):
        from assistant_chat.services import build_staff_response

        supervisor = self._user(Profile.Role.SUPERVISOR, "sup_salon")
        text, _intent, _meta = build_staff_response(supervisor, "¿Cómo están las mediciones por cámara?")
        self.assertIn("Plan Completo", text)

    def test_las_alertas_no_consultan_la_vision(self):
        from operations.services.notifications import generate

        boom = AssertionError("las alertas no deben consultar la visión en el plan Salón")
        with mock.patch("ai_vision.services.live.build_live_state", side_effect=boom), \
                mock.patch("ai_vision.services.checkout.live_checkout", side_effect=boom):
            generate([self.venue])


@override_settings(GI_PLAN="completo")
class PlanCompletoTests(_Base):
    def test_el_menu_muestra_vision_ia(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_comp"))
        r = self.client.get("/gestion/")
        self.assertEqual(r.status_code, 200)
        self.assertContains(r, 'href="/vision/"')

    def test_las_rutas_de_vision_no_se_bloquean(self):
        self.client.force_login(self._user(Profile.Role.VENUE_ADMIN, "adm_comp2"))
        for url in ("/ai/sessions/", "/vision/"):
            self.assertNotEqual(self.client.get(url).status_code, 403, url)

    def test_por_defecto_es_completo(self):
        from core.plan import is_completo

        self.assertTrue(is_completo())
