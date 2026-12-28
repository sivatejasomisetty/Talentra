const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

(async () => {
  const browser = await chromium.launch({channel: process.env.CHROME_CHANNEL || 'chrome'});
  try {
    const page = await browser.newPage({viewport:{width:390,height:844}});
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.setDefaultTimeout(3500);
    const dashboard = path.resolve(__dirname, '../../benchmarks/analytics_dashboard.html');
    await page.goto(pathToFileURL(dashboard).href);
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth),390);
    await page.selectOption('#period','3');
    assert.equal(await page.locator('#monthly-chart circle').count(),3);
    await page.fill('#search','Mumbai');
    assert.equal(await page.locator('tbody tr').count(),1);
    await page.locator('#stage-list button').nth(1).click();
    assert.equal(await page.locator('#headline').textContent(),'520');
    await page.click('#reset-stage');
    assert.equal(await page.locator('#headline').textContent(),'2,706');
    assert.equal(await page.locator('#aging').textContent(),'478');
    await page.selectOption('#cohort','recent');
    await page.selectOption('#measure','joined');
    assert.equal(await page.locator('#aging').textContent(),'130');
    assert.match(await page.locator('.comparison-row').first().textContent(),/^Referral/);
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth),390);
    await page.evaluate(() => {
      const invalid=structuredClone(previewData);
      invalid.applications_by_source[0].recent_joined=999;
      let rejected=false;
      try { validateOverview(invalid); } catch { rejected=true; }
      if(!rejected) throw Error('Invalid source counts accepted');
      const empty=structuredClone(previewData);
      for(const row of empty.applications_by_source) row.recent_joined=0;
      render(empty,true);
    });
    assert.ok((await page.locator('.comparison-row output').first().textContent()).endsWith('\u2014'));
    await page.click('#load-tab');
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth),390);
    const load = {source:'talentra_bench',checked:new Date().toISOString(),bytes:1024,
      active:false,markers:'1'.repeat(58)+'0'.repeat(42)};
    const upload = json => page.setInputFiles('#receipt',{
      name:'test.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(json))
    });
    await page.evaluate(info=>{
      window.showOpenFilePicker=async()=>[{getFile:async()=>new File([JSON.stringify(info)],'local-load.json')}];
      document.getElementById('watch').hidden=false;
    },{...load,active:true,blocked:true,seconds:3600,wait:'Lock/relation'});
    await page.click('#watch');
    await page.getByText(/A PostgreSQL lock/).waitFor();
    await page.click('#watch');
    await upload({source:'local-runner',checked:load.checked,writers:1,
      batch:{first:2950001,last:3000000,started:load.checked}});
    await page.getByText('60 / 100',{exact:true}).waitFor();
    assert.equal(await page.locator('#matrix [data-seen="running"]').count(),1);
    assert.equal(await page.locator('#matrix [data-seen="1"]').count(),0);
    await upload(load);
    await page.getByText('58 / 100',{exact:true}).waitFor();
    await page.locator('#matrix button').nth(58).click();
    assert.match(await page.locator('#batch').textContent(),/2,900,001.*Endpoint unseen/);
    await upload({...load,audit:{profiles:1000000,jobs:100000,applications:5000000,
      applicants:1000000,broken:0,missing:3,unassigned:0}});
    await page.getByText(/6 of 7 checks/).waitFor();
    await upload({...load,markers:'bad'});
    await page.getByText(/Invalid capture/).waitFor();
    assert.ok(await page.locator('#audit').isHidden());
    await page.click('#hiring-tab');
    const data = await page.evaluate(() => previewData);
    data.metrics.median_days_to_join = null;
    const origin = 'https://app.example';
    await page.route(origin + '/analytics', route => route.fulfill({path:dashboard}));
    const login = await browser.newPage();
    login.setDefaultTimeout(4000);
    const issuer = 'https://id.example';
    await login.route(origin + '/analytics', route => route.fulfill({path:dashboard}));
    await login.route(origin + '/auth/browser', route => route.fulfill({json:{
      authority:issuer, client_id:'browser', audience:'api'
    }}));
    await login.route(origin + '/auth/client.js', route => route.fulfill({
      path:path.resolve(__dirname,'../node_modules/oidc-client-ts/dist/browser/oidc-client-ts.min.js')
    }));
    await login.route(issuer + '/.well-known/openid-configuration',route => route.fulfill({
      headers:{'access-control-allow-origin':origin},
      json:{issuer,authorization_endpoint:issuer+'/authorize',token_endpoint:issuer+'/exchange'}
    }));
    await login.route(issuer + '/authorize**',route => route.fulfill({body:'Mock provider'}));
    await login.goto(origin + '/analytics');
    await login.click('#login');
    await login.waitForURL(issuer + '/authorize**');
    const params = new URL(login.url()).searchParams;
    assert.equal(params.get('code_challenge_method'),'S256');
    assert.equal(params.get('response_mode'),'fragment');
    assert.equal(params.get('response_type'),'code');
    await login.close();
    await page.addInitScript(tenantId => {
      window.TALENTRA_AUTH = {tenantId, getAccessToken:async () => 'mock'};
    }, data.tenant_id);
    let status = 200;
    await page.route(origin + '/api/v1/analytics/overview', route =>
      route.fulfill({status,json:status === 200 ? data : {}}));
    await page.goto(origin + '/analytics');
    await page.locator('#dashboard').waitFor();
    assert.equal(await page.locator('.metric-value').last().textContent(),'\u2014');
    data.report_role = 'recruiter';
    data.metrics.registered_candidates = null;
    data.registrations_by_month = [];
    await page.click('#refresh-analytics');
    await page.getByText('Assigned jobs only', {exact:true}).waitFor();
    assert.equal(await page.locator('#registrations-chart').isHidden(),true);
    assert.equal(await page.getByText('Candidates registered',{exact:true}).count(),0);
    for (const code of [403,200]) {
      status = code;
      data.tenant_id = '00000000-0000-4000-8000-000000000103';
      await page.click('#refresh-analytics');
      await page.locator('#connection-message.failed').waitFor();
      assert.equal(await page.locator('#dashboard').isHidden(),true);
      assert.equal(await page.locator('.metric-value').count(),0);
    }
    assert.deepEqual(errors,[]);
    console.log('Dashboard stages, source cohorts, zero joins, lock warning, import, audit, mobile filters, missing median, denied refresh and tenant mismatch passed');
  } finally {
    await browser.close();
  }
})();
