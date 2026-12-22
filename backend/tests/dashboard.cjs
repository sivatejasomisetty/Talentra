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
    for (const code of [403,200]) {
      status = code;
      data.tenant_id = '00000000-0000-4000-8000-000000000103';
      await page.click('#refresh-analytics');
      await page.locator('#connection-message.failed').waitFor();
      assert.equal(await page.locator('#dashboard').isHidden(),true);
      assert.equal(await page.locator('.metric-value').count(),0);
    }
    assert.deepEqual(errors,[]);
    console.log('Dashboard preview, mobile filters, missing median, denied refresh and tenant mismatch passed');
  } finally {
    await browser.close();
  }
})();
