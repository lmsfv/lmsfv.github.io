# Roles por área, menú dinámico, "Mi equipo" y ficha (directiva + delegados) — modo local.
from playwright.sync_api import sync_playwright
errs=[]
U='file:///home/claude/work/lmsfv-gestion/web/index.html'
def ctx_with(b,db,vw=(1400,900),**kw):
    c=b.new_context(viewport={'width':vw[0],'height':vw[1]},**kw); pg=c.new_page()
    pg.on('console',lambda m: errs.append(m.text) if m.type=='error' and 'ERR_' not in m.text and 'CORS' not in m.text else None); pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(300); pg.evaluate("v=>localStorage.setItem('lmsfv_db',v)",db); return c,pg
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
    c0,pg=ctx_with(b,'{}'); pg.evaluate("localStorage.clear()")
    pg.goto(U+'#config'); pg.wait_for_timeout(400)
    pg.fill('#fEqImport textarea','Independiente; ; \nBayer FC; ; \nC.D. City; ; \nPlatense; ; '); pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(400)
    ind=pg.evaluate("Object.entries(S.equipos).find(([i,e])=>e.nombre==='Independiente')[0]")
    db=pg.evaluate("localStorage.getItem('lmsfv_db')")
    # --- secretaria con equipo: menú
    c1,s=ctx_with(b,db); s.goto(U+'?rol=secretaria&equipo='+ind+'&nombre=Secretario#tablero'); s.reload(); s.wait_for_timeout(500)
    nav=[(a.inner_text(),a.get_attribute('class')) for a in s.locator('#nav a').all()]; print('NAV secretaria:',nav)
    s.goto(U+'?rol=secretaria&equipo='+ind+'#tesoreria'); s.wait_for_timeout(400); print('BANNER tesoreria:',s.locator('.banner').all_inner_texts())
    s.click('button[data-act="cargo-new"]'); s.wait_for_timeout(300); print('TOAST cargo (secretaria):',s.locator('.toast').all_inner_texts(), '| modal abierto:',s.locator('#modalForm').count())
    s.goto(U+'?rol=secretaria&equipo='+ind+'#secretaria'); s.wait_for_timeout(400)
    s.click('button[data-act="eq-dir"]'); s.wait_for_timeout(300); print('FICHA modal:',s.locator('#modalForm').inner_text().replace('\n',' | ')[:200])
    s.click('#modalForm [data-fa="del-new"]'); s.wait_for_timeout(300); s.fill('#modalForm input[name=nombre]','Luis Nuila'); s.fill('#modalForm input[name=telefono]','9999-0000'); s.click('#mOk'); s.wait_for_timeout(500)
    print('FICHA tras alta:',s.locator('#modalForm').inner_text().replace('\n',' | ')[:260])
    s.click('#modalForm [data-fa="dir-edit"]'); s.wait_for_timeout(300); s.fill('#modalForm input[name=n0]','Don Fulano'); s.fill('#modalForm input[name=t0]','3333-1111'); s.click('#mOk'); s.wait_for_timeout(500)
    print('FICHA tras directiva:',s.locator('#modalForm').inner_text().replace('\n',' | ')[:200])
    print('BAJA btn (secretaria):',s.locator('#modalForm [data-fa="del-baja"]').count()); s.click('#mCancel'); s.wait_for_timeout(200)
    print('FILA equipos:',[t for t in s.locator('tr[data-row]').all_inner_texts() if 'Independiente' in t][0].replace('\n',' | ')[:160])
    s.goto(U+'?rol=secretaria&equipo='+ind+'#miequipo'); s.wait_for_timeout(500); print('MI EQUIPO tabs:',s.locator('.tabs').inner_text().replace('\n',' | ')); s.screenshot(path='tests/shot_miequipo.png')
    s.click('button[data-tab="miequipo:equipo"]'); s.wait_for_timeout(400); print('MI EQUIPO ficha:',s.locator('main').inner_text().replace('\n',' | ')[:300]); s.screenshot(path='tests/shot_miequipo_ficha.png',full_page=True)
    db2=s.evaluate("localStorage.getItem('lmsfv_db')")
    # --- tesoreria sin equipo
    c2,t=ctx_with(b,db2); t.goto(U+'?rol=tesoreria#tablero'); t.reload(); t.wait_for_timeout(500)
    print('NAV tesoreria:',[a.inner_text() for a in t.locator('#nav a').all()])
    t.goto(U+'?rol=tesoreria#secretaria'); t.wait_for_timeout(400); t.click('button[data-act="eq-new"]'); t.wait_for_timeout(300); print('TOAST eq-new (tesoreria):',t.locator('.toast').all_inner_texts())
    t.goto(U+'?rol=tesoreria#tesoreria'); t.wait_for_timeout(400); t.click('button[data-act="cargo-new"]'); t.wait_for_timeout(300); print('cargo modal (tesoreria):',t.locator('#modalForm').count()); t.click('#mCancel')
    # --- delegado puro: portal con pestaña Equipo, sin baja
    c3,d=ctx_with(b,db2,vw=(390,844),device_scale_factor=2,is_mobile=True,has_touch=True); d.goto(U+'?rol=delegado&equipo='+ind+'#equipo'); d.reload(); d.wait_for_timeout(500)
    print('PORTAL equipo:',d.locator('main').inner_text().replace('\n',' | ')[:260]); print('BAJA btn (delegado):',d.locator('[data-fa="del-baja"]').count(), '| nav items:',d.locator('.dnav a').count())
    d.screenshot(path='tests/shot_deleg_equipo.png',full_page=True)
    # --- consulta
    c4,q=ctx_with(b,db2); q.goto(U+'?rol=consulta#tablero'); q.reload(); q.wait_for_timeout(500); print('NAV consulta:',[(a.inner_text(),a.get_attribute('class')) for a in q.locator('#nav a').all()])
    # --- admin: menú destacado screenshot
    c5,a=ctx_with(b,db2); a.goto(U+'#secretaria'); a.reload(); a.wait_for_timeout(500); a.screenshot(path='tests/shot_admin_menu.png')
    b.close()
print('ERRORS:',errs)
