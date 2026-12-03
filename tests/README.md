# Pruebas locales
`python3 tests/test_delegado.py` abre la app en modo local (sin Supabase) con Chrome y recorre:
importar equipos → cargo → portal del delegado (`?rol=delegado&equipo=<id>`) → reporte de pago con foto →
semáforo en ámbar → validación del Tesorero → recibo → equipo al día. Deja capturas en `tests/shot_*.png`.
El parámetro `?rol=delegado&equipo=<id>&nombre=…` solo funciona en modo local (sin `config.js` configurado).
