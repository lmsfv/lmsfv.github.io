# Prueba local (sin Supabase): rediseño + portal del delegado + validación del Tesorero.
from playwright.sync_api import sync_playwright
import json
errs=[]
U='file:///home/claude/work/lmsfv-gestion/web/index.html'
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
    ctx=b.new_context(viewport={'width':1400,'height':900}); pg=ctx.new_page()
    pg.on('console',lambda m: errs.append(m.text) if m.type=='error' else None)
    pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(600); pg.evaluate("localStorage.clear()")
    pg.goto(U+'#config'); pg.wait_for_timeout(500)
    pg.fill('#fEqImport textarea','Independiente; Mario Guzmán; 3343-7868\nBayer FC; Juan; 1\nC.D. City; Pedro; 2\nPlatense; Luis; 3')
    pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(500)
    eqs=pg.evaluate("Object.entries(JSON.parse(localStorage.getItem('lmsfv_db')).equipos).map(([id,e])=>[id,e.nombre])")
    ind=[i for i,nm in eqs if nm=='Independiente'][0]; print('equipo Independiente id',ind)
    # cargo manual para dejarlo en mora
    pg.goto(U+'#tesoreria'); pg.wait_for_timeout(400)
    pg.click('button[data-act="cargo-new"]'); pg.wait_for_timeout(200)
    pg.select_option('#modalForm select[name=equipoId]',ind)
    pg.fill('#modalForm input[name=monto]','2590'); pg.fill('#modalForm input[name=concepto]','Jornada 1'); pg.click('#mOk'); pg.wait_for_timeout(500)
    pg.goto(U+'#tablero'); pg.wait_for_timeout(400); pg.screenshot(path='tests/shot_admin_tablero.png')
    print('TABLERO semaforo:', [t for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t])
    # ---- delegado (móvil) ----
    m=b.new_context(viewport={'width':390,'height':844},device_scale_factor=2,is_mobile=True,has_touch=True); d=m.new_page()
    d.on('console',lambda x: errs.append(x.text) if x.type=='error' else None); d.on('pageerror',lambda e: errs.append(str(e)))
    # compartir localStorage: copiar
    db=pg.evaluate("localStorage.getItem('lmsfv_db')")
    d.goto(U+'?rol=delegado&equipo='+ind+'&nombre=Mario%20Guzm%C3%A1n#inicio'); d.wait_for_timeout(300)
    d.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db); d.reload(); d.wait_for_timeout(600)
    d.screenshot(path='tests/shot_deleg_inicio.png',full_page=True)
    hero=d.locator('.dp-hero').inner_text(); print('HERO:',hero.replace('\n',' | ')[:300])
    assert 'Independiente' in hero and 'En mora' in hero
    d.click('.dp-cta button[data-go="pago"]'); d.wait_for_timeout(400)
    d.fill('#fPago input[name=monto]','2590'); d.fill('#fPago input[name=ref]','778899')
    d.set_input_files('#fPago input[name=foto]','/tmp/boleta.jpg'); d.wait_for_timeout(900)
    print('CALC:',d.locator('#pagoCalc').inner_text().replace('\n',' | '))
    d.screenshot(path='tests/shot_deleg_pago.png',full_page=True)
    d.click('#btnEnviar'); d.wait_for_timeout(900)
    print('REPORTES:',d.locator('main').inner_text().replace('\n',' | ')[:400])
    d.screenshot(path='tests/shot_deleg_reportes.png',full_page=True)
    # duplicado
    d.goto(U+'?rol=delegado&equipo='+ind+'#pago'); d.wait_for_timeout(500)
    d.fill('#fPago input[name=monto]','100'); d.fill('#fPago input[name=ref]','778899'); d.set_input_files('#fPago input[name=foto]','/tmp/boleta.jpg'); d.wait_for_timeout(600); d.click('#btnEnviar'); d.wait_for_timeout(500)
    print('DUP toast:',d.locator('.toast').all_inner_texts())
    d.goto(U+'?rol=delegado&equipo='+ind+'#inicio'); d.wait_for_timeout(500); print('HERO2:',d.locator('.dp-hero').inner_text().replace('\n',' | ')[:200])
    d.screenshot(path='tests/shot_deleg_inicio2.png',full_page=True)
    # ---- Tesorero valida ----
    db2=d.evaluate("localStorage.getItem('lmsfv_db')"); pg.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db2)
    pg.goto(U+'#tablero'); pg.reload(); pg.wait_for_timeout(600)
    print('TABLERO2:', [t for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t], '| KPI pagos:', pg.locator('.card.kpi').all_inner_texts()[-1])
    pg.click('a[data-act="go-pagos"]'); pg.wait_for_timeout(600)
    print('PAGOS tab:', pg.locator('main').inner_text().replace('\n',' | ')[:500])
    pg.screenshot(path='tests/shot_admin_pagos.png',full_page=True)
    pg.click('button[data-act="pago-ver"]'); pg.wait_for_timeout(500); print('IMG en modal:',pg.locator('#cmpBox img').count()); pg.click('#mCancel'); pg.wait_for_timeout(200)
    pg.click('button[data-act="pago-val"]'); pg.wait_for_timeout(400); print('VAL modal:',pg.locator('#modalForm').inner_text().replace('\n',' | ')[:300])
    pg.fill('#modalForm input[name=recibidoPor]','Tesorero'); pg.click('#mOk'); pg.wait_for_timeout(1000)
    print('RECIBO modal:',pg.locator('#recFrame').count()); pg.click('#mCancel'); pg.wait_for_timeout(300)
    print('PAGOS tab2:', pg.locator('main').inner_text().replace('\n',' | ')[:400])
    pg.goto(U+'#tablero'); pg.wait_for_timeout(500); print('TABLERO3:', [t for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t])
    pg.screenshot(path='tests/shot_admin_tablero2.png')
    # delegado ve validado
    db3=pg.evaluate("localStorage.getItem('lmsfv_db')"); d.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db3)
    d.goto(U+'?rol=delegado&equipo='+ind+'#reportes'); d.reload(); d.wait_for_timeout(600); print('REPORTES2:',d.locator('main').inner_text().replace('\n',' | ')[:300])
    d.goto(U+'?rol=delegado&equipo='+ind+'#cuenta'); d.wait_for_timeout(500); d.screenshot(path='tests/shot_deleg_cuenta.png',full_page=True)
    # login screen look
    l=ctx.new_page(); l.goto(U); l.wait_for_timeout(300); l.evaluate("renderLogin()"); l.wait_for_timeout(300); l.screenshot(path='tests/shot_login.png')
    b.close()
print('ERRORS:',errs)
