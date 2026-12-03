from playwright.sync_api import sync_playwright
import datetime
errs=[]; U='file:///home/claude/work/lmsfv-gestion/web/index.html'
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']); c=b.new_context(viewport={'width':1400,'height':900}); pg=c.new_page()
    pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(300); pg.evaluate("localStorage.clear()"); pg.goto(U+'#config'); pg.wait_for_timeout(300)
    pg.fill('#fEqImport textarea','Independiente; ; \nBayer FC; ; \nC.D. City; ; \nPlatense; ; '); pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(400)
    ids=pg.evaluate("Object.fromEntries(Object.entries(S.equipos).map(([i,e])=>[e.nombre,i]))"); ind=ids['Independiente']; bay=ids['Bayer FC']
    # contabilidad
    pg.fill('#fContab input[name=saldoBancoInicial]','15000'); pg.click('#fContab button[type=submit]'); pg.wait_for_timeout(300)
    # cargos: Independiente y Bayer en mora
    for eq,monto in [(ind,'2590'),(bay,'300')]:
        pg.goto(U+'#tesoreria'); pg.wait_for_timeout(300); pg.click('button[data-act="cargo-new"]'); pg.wait_for_timeout(200)
        pg.select_option('#modalForm select[name=equipoId]',eq); pg.fill('#modalForm input[name=monto]',monto); pg.fill('#modalForm input[name=concepto]','Jornada 1'); pg.click('#mOk'); pg.wait_for_timeout(400)
    # partido próximo Independiente vs Bayer + activar jornada con corte ya pasado
    today=datetime.date.today().isoformat()
    pg.goto(U+'#competencia'); pg.wait_for_timeout(300); pg.click('button[data-act="p-new"]'); pg.wait_for_timeout(200)
    pg.select_option('#modalForm select[name=localId]',ind); pg.select_option('#modalForm select[name=visitaId]',bay); pg.fill('#modalForm input[name=jornada]','1'); pg.fill('#modalForm input[name=fecha]',today); pg.click('#mOk'); pg.wait_for_timeout(400)
    pg.fill('#fJornada input[name=numero]','1'); pg.fill('#fJornada input[name=fecha]',today); pg.fill('#fJornada input[name=corte]','00:01'); pg.click('#fJornada button[type=submit]'); pg.wait_for_timeout(400)
    print('JORNADA card:',pg.locator('#fJornada').locator('..').locator('..').inner_text().replace('\n',' | ')[:200])
    # pago de Bayer cargado ahora (después del corte) → posible mora
    pg.goto(U+'#tesoreria'); pg.wait_for_timeout(300); pg.click('button[data-act="dep-new"]'); pg.wait_for_timeout(200)
    pg.select_option('#modalForm select[name=equipoId]',bay); pg.fill('#modalForm input[name=monto]','300'); pg.fill('#modalForm input[name=ref]','T-1'); pg.click('#mOk'); pg.wait_for_timeout(800); pg.click('#mCancel'); pg.wait_for_timeout(200)
    pg.goto(U+'#tablero'); pg.wait_for_timeout(400)
    print('TABLERO:',[t.replace('\t',' | ') for t in pg.locator('main table tr').all_inner_texts() if 'Independiente' in t or 'Bayer' in t], '| linea:',pg.locator('.hero3d-banner .sub').inner_text()[:140])
    # sanción a un jugador de Bayer (vía función)
    pg.evaluate("async b=>{ const jid=Store.newId(); await Store.set('jugadores',jid,{nombre:'Juan Pérez',equipoId:b,carnet:'1'}); await aplicarSancion({catId:'21.1',jugadorId:jid}); }",bay); pg.wait_for_timeout(500)
    db=pg.evaluate("localStorage.getItem('lmsfv_db')")
    # reportes
    pg.goto(U+'#reportes'); pg.wait_for_timeout(300); pg.click('button[data-tab="reportes:resultados"]'); pg.wait_for_timeout(300); print('ER:',pg.locator('#erDoc').inner_text().replace('\n',' | ')[:420])
    pg.click('button[data-tab="reportes:balance"]'); pg.wait_for_timeout(300); print('BG:',pg.locator('#bgDoc').inner_text().replace('\n',' | ')[:520]); pg.screenshot(path='tests/shot_balance.png',full_page=True)
    # delegado de Independiente (móvil)
    m=b.new_context(viewport={'width':390,'height':844},device_scale_factor=2,is_mobile=True,has_touch=True); d=m.new_page(); d.on('pageerror',lambda e: errs.append(str(e)))
    d.goto(U+'?rol=delegado&equipo='+ind+'#inicio'); d.wait_for_timeout(300); d.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db); d.reload(); d.wait_for_timeout(900)
    print('PORTAL:',d.locator('main').inner_text().replace('\n',' | ')[:900]); d.screenshot(path='tests/shot_deleg_solvencia.png',full_page=True)
    b.close()
print('ERRORS:',errs)
