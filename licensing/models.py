import secrets

from django.db import models


def new_installation_code():
    a, b = secrets.token_hex(2).upper(), secrets.token_hex(2).upper()
    return f"LOC-{a}-{b}"


class LicenseState(models.Model):
    """Fila única (pk=1) con la licencia de esta instalación."""

    installation_code = models.CharField(max_length=20, unique=True, default=new_installation_code)
    token = models.TextField(blank=True)
    customer = models.CharField(max_length=120, blank=True)
    plan = models.CharField(max_length=60, blank=True)
    billing = models.CharField(max_length=20, blank=True)  # mensual | anual
    issued_on = models.DateField(null=True, blank=True)
    expires_on = models.DateField(null=True, blank=True)
    last_seen_on = models.DateField(null=True, blank=True)  # protege contra retroceder el reloj
    activated_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        verbose_name = "licencia"
        verbose_name_plural = "licencia"

    @classmethod
    def get(cls):
        obj, _ = cls.objects.get_or_create(pk=1)
        return obj

    def __str__(self):
        return f"{self.installation_code} · vence {self.expires_on or '—'}"
