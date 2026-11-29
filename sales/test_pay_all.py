"""Caja: botón «Pagar toda la mesa» (cobra de una vez los pedidos confirmados de una mesa)."""
from decimal import Decimal

from django.contrib.auth.models import User
from django.test import TestCase

from authentication.models import Profile
from menus.models import Dish, Menu
from operations.models import RestaurantTable, ServiceSession
from sales.models import Order
from venues.models import Venue


class PagarTodaLaMesaTests(TestCase):
    def setUp(self):
        self.venue = Venue.objects.create(name="Local pago")
        menu = Menu.objects.create(venue=self.venue, name="Carta")
        self.dish = Dish.objects.create(menu=menu, name="Plato", price=Decimal("8000"))
        self.table = RestaurantTable.objects.create(venue=self.venue, code="P1", capacity=4)
        self.admin = self._user("cajero_admin", Profile.Role.PLATFORM_ADMIN)
        self.session = ServiceSession.objects.create(table=self.table, guests_count=2, created_by=self.admin)
        self.client.force_login(self.admin)

    def _user(self, name, role):
        user = User.objects.create_user(name, password="Test12345!")
        profile, _ = Profile.objects.get_or_create(user=user)
        profile.role = role
        profile.save()
        profile.venues.add(self.venue)
        return user

    def _pedido(self, cantidad=1, confirmar=True):
        self.client.post("/sales/create/", {"service_session": self.session.id, "notes": ""})
        order = Order.objects.filter(service_session=self.session).order_by("-id").first()
        self.client.post(f"/sales/{order.id}/items/add/", {"dish": self.dish.id, "quantity": cantidad, "notes": ""})
        if confirmar:
            self.client.post(f"/sales/{order.id}/confirm/")
        order.refresh_from_db()
        return order

    def _pagar_todo(self, metodo="CASH"):
        return self.client.post(f"/sales/mesa/{self.session.id}/pay-all/", {"payment_method": metodo})

    def test_cobra_todos_los_pedidos_confirmados(self):
        a, b = self._pedido(1), self._pedido(2)
        self.assertEqual(a.status, Order.Status.CONFIRMED)
        r = self._pagar_todo()
        self.assertEqual(r.status_code, 302)
        for order in (a, b):
            order.refresh_from_db()
            self.assertEqual(order.status, Order.Status.PAID)
            self.assertEqual(order.payment_method, "CASH")
            self.assertIsNotNone(order.paid_at)

    def test_no_cobra_pedidos_abiertos_sin_confirmar(self):
        confirmado = self._pedido(1)
        abierto = self._pedido(1, confirmar=False)
        self.assertEqual(abierto.status, Order.Status.OPEN)
        self._pagar_todo()
        confirmado.refresh_from_db()
        abierto.refresh_from_db()
        self.assertEqual(confirmado.status, Order.Status.PAID)
        self.assertEqual(abierto.status, Order.Status.OPEN)

    def test_medio_de_pago_invalido_no_cobra_nada(self):
        a = self._pedido(1)
        self._pagar_todo("BITCOIN")
        a.refresh_from_db()
        self.assertEqual(a.status, Order.Status.CONFIRMED)

    def test_sin_pedidos_confirmados_no_falla(self):
        r = self._pagar_todo()
        self.assertEqual(r.status_code, 302)

    def test_es_todo_o_nada_si_un_pedido_falla(self):
        a, b = self._pedido(1), self._pedido(1)
        from unittest import mock

        original = Order.mark_as_paid
        llamadas = {"n": 0}

        def falla_en_el_segundo(self_, metodo):
            llamadas["n"] += 1
            if llamadas["n"] == 2:
                from django.core.exceptions import ValidationError

                raise ValidationError("pedido invalido de prueba")
            return original(self_, metodo)

        with mock.patch.object(Order, "mark_as_paid", falla_en_el_segundo):
            self._pagar_todo()
        a.refresh_from_db()
        b.refresh_from_db()
        self.assertEqual(a.status, Order.Status.CONFIRMED, "no debe quedar a medias")
        self.assertEqual(b.status, Order.Status.CONFIRMED)

    def test_rol_sin_permiso_no_puede_cobrar(self):
        a = self._pedido(1)
        cocina = self._user("cocinero", Profile.Role.KITCHEN)
        self.client.force_login(cocina)
        r = self._pagar_todo()
        self.assertEqual(r.status_code, 403)
        a.refresh_from_db()
        self.assertEqual(a.status, Order.Status.CONFIRMED)

    def test_solo_por_post(self):
        self._pedido(1)
        self.assertEqual(self.client.get(f"/sales/mesa/{self.session.id}/pay-all/").status_code, 405)

    def test_la_caja_muestra_el_boton_con_dos_o_mas_pedidos(self):
        self._pedido(1)
        self.assertNotContains(self.client.get("/caja/"), "Pagar toda la mesa")
        self._pedido(1)
        r = self.client.get("/caja/")
        self.assertContains(r, "Pagar toda la mesa")
        self.assertContains(r, "Por separado")
        self.assertContains(r, "Todo junto")

    def test_pedido_vacio_de_cero_pesos(self):
        # Documenta que ocurre con un pedido de $0 (no se asume una regla; se observa).
        vacio = self._pedido(0, confirmar=False)
        self.client.post(f"/sales/{vacio.id}/confirm/")
        vacio.refresh_from_db()
        self.assertIn(vacio.status, (Order.Status.OPEN, Order.Status.CONFIRMED))
