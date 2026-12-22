"""Run with Playwright and Chrome. All network responses are local test fixtures."""
from playwright.sync_api import sync_playwright
from pathlib import Path
import re, shutil
assets=Path(__file__).resolve().parents[1]
errors=[]
def route(r):
    u=r.request.url
    if u.startswith('file:'): return r.continue_()
    if u.startswith('https://player.vidfast.vc/'):
        return r.fulfill(content_type='text/html',body="""<style>body{color:white;background:#20202b}button{padding:26px}</style>
        <button id="control" onclick="window.open('https://ads.invalid');this.textContent='Paused'">Pause</button>
        <button id="unmute" onclick="try{top.location='https://ads.invalid'}catch(e){}this.textContent='Unmuted'">Unmute</button>
        <a target="_blank" href="https://ads.invalid">Ad</a><div><video muted></video></div>""")
    if u.startswith('https://v3-cinemeta.strem.io'):
        kind='series' if '/series/' in u else 'movie'
        data={'metas':[{'id':f'tt{i:07}', 'name':name,'genres':['Drama','Action'],'releaseInfo':'2025','imdbRating':'7.8'} for i,name in enumerate(['The Last Horizon','City Lights','Through the Night','Fern','Waves'] if kind=='movie' else ['Threshold','Dust','Hidden Valley','After the Fall'])]}
        if '/meta/' in u: data={'meta':{'description':'Sample synopsis','videos':[{'season':1,'episode':1,'name':'Pilot'},{'season':2,'episode':4,'name':'Hello'}]}}
        return r.fulfill(json=data,headers={'Access-Control-Allow-Origin':'*'})
    errors.append('Unexpected request '+u)
    r.abort()
with sync_playwright() as p:
    b=p.chromium.launch(executable_path=shutil.which('google-chrome') or shutil.which('chromium'))
    ctx=b.new_context(viewport={'width':390,'height':760},has_touch=True,is_mobile=True)
    ctx.route('**/*',route)
    js=re.search('let inlinePlayback = #"""(.*?)"""#',(assets/'AppDelegate.swift').read_text(),re.S)[1]
    ctx.add_init_script(js)
    page=ctx.new_page()
    page.set_default_timeout(8000)
    page.on('pageerror', lambda e: errors.append(str(e)))
    ctx.on('page', lambda popup: errors.append('Unexpected popup'))
    page.goto((assets/'index.html').as_uri())
    page.tap('[data-digit="1"]')
    page.tap('#pinDelete')
    for d in re.search('const PASSCODE="(.*?)"',(assets/'index.html').read_text())[1]: page.tap('[data-digit="'+d+'"]')
    page.wait_for_selector('#hero:visible')
    page.wait_for_selector('#intro',state='hidden')
    assert page.evaluate("embedURL({id:550})")=="https://player.vidfast.vc/movie/550"
    assert page.evaluate("embedURL({id:1399},{season:1,episode:1})")=="https://player.vidfast.vc/tv/1399/1/1"
    page.tap('#featuredPlay')
    f=page.frame_locator('#frame')
    assert page.locator('#frame').get_attribute("sandbox")=="allow-scripts allow-same-origin"
    first_frame=page.query_selector('#frame')
    assert first_frame.get_attribute('src')=='https://player.vidfast.vc/movie/tt0000000?autoPlay=true'
    page.evaluate("playerResponse(document.getElementById('frame').src,403)")
    assert '403' in page.locator('#playerStatus').inner_text()
    page.tap('#playerRetry')
    assert not first_frame.evaluate('el=>el.isConnected')
    assert page.locator('#frame').get_attribute('src')=='https://player.vidfast.vc/movie/tt0000000'
    f.locator('#control').tap()
    f.locator('#unmute').tap()
    f.locator('a').tap()
    assert f.locator('#control').text_content()=='Paused' and f.locator('#unmute').text_content()=='Unmuted'
    assert f.locator('video').evaluate('v=>v.playsInline')
    page.wait_for_timeout(3200)
    assert len(ctx.pages)==1 and page.url.startswith('file:')
    for w,h in [(390,760),(780,350),(320,568),(1024,768)]:
        page.set_viewport_size(dict(width=w,height=h))
        page.wait_for_timeout(100)
        assert page.locator('#playerClose').is_visible()
        assert page.evaluate("""()=>{let b=playerClose.getBoundingClientRect(),f=document.getElementById('frame').getBoundingClientRect();return b.width>=44&&b.height>=44&&b.right<=innerWidth+1&&b.top>=0&&(b.bottom<=f.top || b.left>=f.right)&&playerClose.contains(document.elementFromPoint(b.left+22,b.top+22))}""")
    page.tap('#playerClose')
    page.wait_for_timeout(120)
    assert not page.locator('#frame').count() and page.locator('#hero').is_visible()
    print('PASS popup, top redirects, play/pause controls, playsinline, X after delay and rotation, frame cleanup',flush=True)
    page.set_viewport_size(dict(width=375,height=667))
    page.tap('#featuredInfo')
    page.tap('.detailBody .playBtn')
    page.tap('#playerClose')
    page.tap('#detailClose')
    page.tap('[data-kind="series"]')
    page.locator('.movie').first.tap()
    page.select_option('.seasonSelect','2')
    page.tap('.episodeBtn')
    assert page.locator('#frame').get_attribute('src')=='https://player.vidfast.vc/tv/tt0000000/2/4?autoPlay=true'
    page.tap('#playerClose')
    page.wait_for_timeout(150)
    assert page.locator('.seasonSelect').input_value()=='2'
    page.tap('#detailClose')
    page.tap('#openSearch')
    page.fill('#search','sample')
    page.wait_for_selector('text=Search results')
    page.tap('#cancelSearch')
    page.tap('#home')
    for w,h in [(320,568),(390,760),(780,350),(1024,768)]:
        page.set_viewport_size(dict(width=w,height=h))
        page.wait_for_timeout(100)
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
        assert page.locator('#openSearch').bounding_box()['x'] < w
    # Only the native app, which enforces navigation itself, uses the unrestricted frame.
    page.evaluate("window.mongflixNativePlayer=true")
    page.tap('#featuredPlay')
    assert page.locator('#frame').get_attribute('sandbox') is None
    f.locator('video').evaluate("v=>v.dispatchEvent(new Event('playing'))")
    page.wait_for_selector('#frame[data-playing="true"]')
    page.evaluate('window.dispatchEvent(new Event("pagehide"))')
    assert page.locator('#secureGate').is_visible() and not page.locator('#frame').count()
    assert not errors,errors
    print('PASS details, episodes, search, back, layout widths, background lock')
    b.close()
