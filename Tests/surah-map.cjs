// Optional offline browser check. Supply playwright-core and CHROMIUM_PATH locally.
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const path = require('node:path');
const {pathToFileURL} = require('node:url');

async function verify() {
    const browser = await chromium.launch({
        executablePath: process.env.CHROMIUM_PATH, headless:true, chromiumSandbox:true
    });
    try {
        const page = await browser.newPage({viewport:{width:1200,height:900}, offline:true});
        const errors = [];
        page.setDefaultTimeout(8000);
        page.on('pageerror', error => errors.push(error.message));
        const file = path.resolve(process.argv[2] || 'build/warsh-corpus/surah-map.html');
        await page.goto(pathToFileURL(file).href);
        await page.waitForSelector('.pair');
        await page.locator('button[data-id="53"]').click();
        await page.waitForSelector('.pair');
        assert.equal(await page.locator('.pair b').count(),32);
        await page.selectOption('#source','4');
        await page.selectOption('#mode','3');
        await page.selectOption('#width','24');
        await page.waitForSelector('.pair');
        assert.equal(await page.locator('.pair b').count(),2);
        assert.equal(await page.locator('.pair mark').count(),2);
        await page.setViewportSize({width:390,height:844});
        assert(await page.evaluate(()=>document.body.scrollWidth<=innerWidth));
        await page.selectOption('#mode','0');
        assert(await page.locator('#width').isDisabled());
        await page.selectOption('#mode','2');
        await page.selectOption('#width','18');
        assert.equal(await page.locator('#links button').count(),0);
        // Test every displayed match against the original Arabic before and after highlighting.
        const checked = await page.evaluate(() => {
            const key = s => s.replace(/[^ء-غف-يٱیے]+/gu,'');
            let count=0;
            for (const [,,sample,refs,positions,width] of data.groups) {
                const sampleKey = key(sample);
                refs.forEach((ref,i) => {
                    const text = data.verses[ref][0];
                    const words = text.match(/[^\s_۞۩﴿﴾0-9]+/gu);
                    for (const start of positions[i]) {
                        if (key(words.slice(start,start+width).join(' ')) !== sampleKey)
                            throw Error('Incorrect span at '+ref);
                        count++;
                    }
                    if (highlight(text,positions[i],width).textContent !== text)
                        throw Error('Changed text at '+ref);
                });
            }
            return count;
        });
        assert.deepEqual(errors,[]);
        console.log('Verified',checked,'wording locations, full text and mobile layout offline.');
    } finally {
        await browser.close();
    }
}
verify().catch(error => { console.error(error); process.exitCode = 1; });
