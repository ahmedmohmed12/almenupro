const url =
  'https://www.talabat.com/ar/kuwait/restaurant/737552/nour-alyaman-ardhiya?aid=40';

const BROWSER_HEADERS = {
  'User-Agent':
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
  Accept:
    'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Language': 'ar-KW,ar;q=0.9,en-US;q=0.8,en;q=0.7',
  'Cache-Control': 'no-cache',
  Pragma: 'no-cache',
  Referer: 'https://www.talabat.com/ar/kuwait',
  'Sec-Fetch-Dest': 'document',
  'Sec-Fetch-Mode': 'navigate',
  'Sec-Fetch-Site': 'same-origin',
  'Sec-Fetch-User': '?1',
  'Upgrade-Insecure-Requests': '1',
  'sec-ch-ua': '"Chromium";v="131", "Not_A Brand";v="24"',
  'sec-ch-ua-mobile': '?0',
  'sec-ch-ua-platform': '"Windows"',
};

async function probe(label, fetchUrl, headers = BROWSER_HEADERS) {
  const res = await fetch(fetchUrl, { headers, redirect: 'follow' });
  const text = await res.text();
  console.log(label, res.status, text.length, text.slice(0, 80).replace(/\s+/g, ' '));
  return { res, text };
}

async function main() {
  await probe('html', url);
  const apiCandidates = [
    'https://www.talabat.com/kuwait/nextMenuBff/branch-menus/737552',
    'https://www.talabat.com/kuwait/nextMenuBff/branch-menus/737552/choices',
    'https://www.talabat.com/kuwait/nextMenuBff/branch-menus/737552/menu',
    'https://www.talabat.com/kuwait/nextMenuBff/vendors/737552/menu',
    'https://www.talabat.com/nextMenuBff/branch-menus/737552',
    'https://www.talabat.com/kw/nextMenuBff/branch-menus/737552',
    'https://www.talabat.com/kuwait/nextSearchApi/v3/vendor/737552',
    'https://www.talabat.com/nextSearchApi/v3/vendor/737552?countryId=1',
  ];
  const jsonHeaders = {
    ...BROWSER_HEADERS,
    Accept: 'application/json, text/plain, */*',
    Referer: url,
  };
  for (const apiUrl of apiCandidates) {
    try {
      await probe('api ' + apiUrl, apiUrl, jsonHeaders);
    } catch (e) {
      console.log('api fail', apiUrl, e.message);
    }
  }
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});