from playwright.sync_api import sync_playwright
errs=[]; U='file:///home/claude/work/lmsfv-gestion/web/index.html'
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox']); c=b.new_context(viewport={'width':1400,'height':900}); pg=c.new_page()
    pg.on('pageerror',lambda e: errs.append(str(e)))
    pg.goto(U); pg.wait_for_timeout(300); pg.evaluate("localStorage.clear()"); pg.goto(U+'#config'); pg.wait_for_timeout(300)
    pg.fill('#fEqImport textarea','Independiente; ; \nBayer FC; ; '); pg.click('#fEqImport button[type=submit]'); pg.wait_for_timeout(400)
    ind=pg.evaluate("Object.entries(S.equipos).find(([i,e])=>e.nombre==='Independiente')[0]")
    pg.evaluate("id=>Store.verComo('tesoreria',id)",ind); pg.wait_for_timeout(400)
    print('VISTA tesoreria nav:',[a.inner_text() for a in pg.locator('#nav a').all()], '| barra:',pg.locator('.vista-bar').inner_text().replace('\n',' ')[:120], '| pill:',pg.locator('#rolePill').inner_text())
    pg.goto(U+'#secretaria'); pg.wait_for_timeout(300); pg.click('button[data-act="eq-new"]'); pg.wait_for_timeout(200); print('TOAST:',pg.locator('.toast').all_inner_texts())
    pg.screenshot(path='tests/shot_vista_tesoreria.png')
    pg.evaluate("id=>Store.verComo('delegado',id)",ind); pg.wait_for_timeout(500)
    print('VISTA delegado:',pg.locator('.dp-hero').count(), pg.locator('.dnav a').count(), '| body delegado:',pg.evaluate("document.body.classList.contains('delegado')"), '| barra:',pg.locator('.vista-bar').count())
    pg.screenshot(path='tests/shot_vista_delegado.png')
    pg.click('#btnSalirVista'); pg.wait_for_timeout(500)
    print('VOLVER:',pg.evaluate("[location.hash, Store.isAdmin, Store.vistaComo, document.body.classList.contains('delegado')]"), [a.inner_text() for a in pg.locator('#nav a').all()])
    b.close()
print('ERRORS:',errs)
