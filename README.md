# LMSFV Gestión

Sistema de la **Liga Mayor Sampedrana de Fútbol de Veteranos** para Secretaría, Competencia,
Disciplina y Tesorería: equipos y jugadores, calendario y resultados, expedientes disciplinarios
con el Código de Penas precargado, cuenta corriente por equipo con recibos y comprobantes
imprimibles, estados de cuenta, egresos de la Liga, reportes y auditoría.

- Aplicación de una sola página (`web/index.html`), sin compilación.
- Base de datos y usuarios en **Supabase** (PostgreSQL); publicación en **Netlify** o **Vercel**.
- Roles: administrador (Junta Directiva), operador, consulta y delegado.
- Sin Supabase configurado, funciona en modo local (datos en el navegador) para pruebas.

Puesta en marcha paso a paso: [`docs/DESPLIEGUE.md`](docs/DESPLIEGUE.md). Modelo de datos:
[`docs/MODELO.md`](docs/MODELO.md).

## Desarrollo
No hay dependencias que instalar. Para probar en la computadora:
```
cd web && python3 -m http.server 8080
```
y abrir http://localhost:8080. Con `web/config.js` vacío corre en modo local.

## Licencia
Uso interno de la Liga Mayor Sampedrana de Fútbol de Veteranos.
