from .plan import is_salon


def plan(request):
    salon = is_salon()
    return {"gi_plan": "salon" if salon else "completo", "plan_completo": not salon}
