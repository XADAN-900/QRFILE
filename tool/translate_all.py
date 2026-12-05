"""QRFILE otomatik çeviri sistemi.

1. Koddaki tüm arayüz metinlerini bulur (L('...') ve QrFileException('...')).
2. Elle yazılmış çevirileri (tool/l10n/manual/<dil>.json) temel alır.
3. Eksik kalan her metni Google Translate'in desteklediği TÜM dillere
   (deep-translator / GoogleTranslator, API anahtarı gerekmez) otomatik çevirir.
4. Sonucu uygulamaya gömülen assets/l10n/<dil>.json dosyalarına yazar.

Uygulama çalışırken internet kullanmaz; telefonun dili neyse o dosyayı yükler.
Çeviri yapılamazsa (ağ hatası vb.) mevcut çeviriler korunur, eksikler İngilizce kalır.

Kullanım:  python3 -u tool/translate_all.py [--offline] [--budget DAKIKA]
"""
import concurrent.futures as cf
import glob
import json
import os
import re
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANUAL = os.path.join(ROOT, 'tool', 'l10n', 'manual')
OUT = os.path.join(ROOT, 'assets', 'l10n')
CACHE = os.path.join(ROOT, 'tool', 'l10n', 'auto_cache.json')

# Google Translate'in desteklediği tüm diller (Google kodları)
GOOGLE_LANGS = '''af sq am ar hy as ay az bm eu be bn bho bs bg ca ceb ny zh-CN zh-TW co hr cs da dv
doi nl eo et ee tl fi fr fy gl ka de el gn gu ht ha haw iw hi hmn hu is ig ilo id ga it ja jw kn kk
km rw gom ko kri ku ckb ky lo la lv ln lt lg lb mk mai mg ms ml mt mi mr mni-Mtei lus mn my ne no
or om ps fa pl pt pa qu ro ru sm sa gd nso sr st sn sd si sk sl so es su sw sv tg ta tt te th ti ts
tr tk ak uk ur ug uz vi cy xh yi yo zu'''.split()

# Google kodu -> uygulamanın kullandığı dil kodu (Android Locale.languageCode)
GOOGLE_TO_APP = {'iw': 'he', 'jw': 'jv', 'zh-CN': 'zh', 'zh-TW': 'zh-TW', 'tl': 'fil',
                 'gom': 'kok', 'mni-Mtei': 'mni'}
ENDPOINT = 'https://translate.googleapis.com/translate_a/single'


class GoogleClient:
    """Google Translate (ücretsiz uç nokta, API anahtarı yok) için zaman aşımlı istemci."""

    def __init__(self, source, target):
        import requests
        self.s = requests.Session()
        self.src, self.tgt = source, target

    def translate(self, text, tries=5):
        for a in range(tries):
            r = self.s.get(ENDPOINT, params={'client': 'gtx', 'sl': self.src, 'tl': self.tgt,
                                             'dt': 't', 'ie': 'UTF-8', 'oe': 'UTF-8', 'q': text},
                           timeout=25)
            if r.status_code == 429 or r.status_code >= 500:
                time.sleep(15 * (a + 1))  # Google hız sınırı: bekle ve tekrar dene
                continue
            r.raise_for_status()
            data = r.json()
            return ''.join(seg[0] for seg in data[0] if seg and seg[0])
        raise RuntimeError('translate_a/single: %d' % r.status_code)

LIT = re.compile(r"\b(?:L|QrFileException)\(\s*'((?:[^'\\\n]|\\.)*)'")


def dart_unescape(s):
    return re.sub(r"\\(.)", lambda m: {'n': '\n', 't': '\t'}.get(m.group(1), m.group(1)), s)


def extract_keys():
    keys = []
    for f in sorted(glob.glob(os.path.join(ROOT, 'lib', '**', '*.dart'), recursive=True)):
        if f.endswith('l10n.dart'):
            continue
        for m in LIT.finditer(open(f, encoding='utf-8').read()):
            k = dart_unescape(m.group(1))
            if k not in keys:
                keys.append(k)
    return keys


PH = re.compile(r'\{\s*([0-9٠-٩۰-۹०-९０-９])\s*\}')


def norm_placeholders(s):
    return PH.sub(lambda m: '{%d}' % int(m.group(1)), s)


def placeholders(s):
    return sorted(set(re.findall(r'\{\d\}', s)))


def chunks(items, limit=1500):
    cur, size = [], 0
    for i, t in items:
        line = '§%d§ %s' % (i, t.replace('\n', ' ¶ '))
        if cur and size + len(line) + 1 > limit:
            yield cur
            cur, size = [], 0
        cur.append((i, line))
        size += len(line) + 1
    if cur:
        yield cur


MARK = re.compile(r'§\s*([0-9٠-٩۰-۹०-९０-９]+)\s*§')


def parse_chunk(text):
    out = {}
    parts = MARK.split(text)
    for j in range(1, len(parts) - 1, 2):
        try:
            idx = int(parts[j])
        except ValueError:
            continue
        val = parts[j + 1].strip()
        val = re.sub(r'\s*¶\s*', '\n', val)
        out[idx] = val
    return out


def translate_language(gcode, keys, translator_cls, retries=3, deadline=None):
    """Bir dile, verilen tüm anahtarları çevirir. {anahtar: çeviri} döner."""
    tr = translator_cls(source='en', target=gcode)
    result = {}
    single_budget = 25  # parça çözülemezse tek tek deneme sınırı
    items = list(enumerate(keys))
    for chunk in chunks(items):
        text = '\n'.join(line for _, line in chunk)
        got = {}
        for attempt in range(retries):
            if deadline and time.time() > deadline:
                return result
            try:
                got = parse_chunk(tr.translate(text) or '')
                break
            except Exception:
                time.sleep(2 * (attempt + 1))
        for i, _ in chunk:
            v = got.get(i)
            if v is not None:
                v = norm_placeholders(v)
            if v is None or not v or placeholders(v) != placeholders(keys[i]):
                # Tek tek yeniden dene (sınırlı sayıda)
                if single_budget <= 0 or (deadline and time.time() > deadline):
                    continue
                single_budget -= 1
                try:
                    v = norm_placeholders(tr.translate(keys[i]) or '')
                except Exception:
                    v = None
                if not v or placeholders(v) != placeholders(keys[i]):
                    continue
            result[keys[i]] = v
        time.sleep(0.3)
    return result


def main():
    offline = '--offline' in sys.argv
    keys = extract_keys()
    print('Metin sayısı:', len(keys))
    manual = {}
    for f in glob.glob(os.path.join(MANUAL, '*.json')):
        manual[os.path.basename(f)[:-5]] = json.load(open(f, encoding='utf-8'))
    cache = {}
    if os.path.exists(CACHE):
        cache = json.load(open(CACHE, encoding='utf-8'))

    budget_min = 15
    if '--budget' in sys.argv:
        budget_min = float(sys.argv[sys.argv.index('--budget') + 1])
    deadline = time.time() + budget_min * 60
    langs = {GOOGLE_TO_APP.get(g, g): g for g in GOOGLE_LANGS}
    print('Google dilleri:', len(langs))
    if not offline:
        try:
            print('Bağlantı testi:', GoogleClient('en', 'de').translate('Save file', tries=8), flush=True)
        except Exception as e:  # ağ yoksa yalnızca mevcut çeviriler
            print('Otomatik çeviri kullanılamıyor:', e)
            offline = True

    todo = {}
    for app, g in langs.items():
        have = dict(cache.get(app, {}))
        have.update(manual.get(app, {}))
        missing = [k for k in keys if k not in have]
        if missing:
            todo[app] = (g, missing)

    if todo and not offline:
        print('Çevrilecek dil:', len(todo))
        with cf.ThreadPoolExecutor(max_workers=4) as ex:
            futs = {ex.submit(translate_language, g, miss, GoogleClient, 3, deadline): app
                    for app, (g, miss) in todo.items()}
            for fut in cf.as_completed(futs):
                app = futs[fut]
                try:
                    res = fut.result()
                except Exception as e:
                    print(app, 'HATA', e)
                    continue
                cache.setdefault(app, {}).update(res)
                print('%-8s +%d' % (app, len(res)), flush=True)
        os.makedirs(os.path.dirname(CACHE), exist_ok=True)
        json.dump(cache, open(CACHE, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)

    os.makedirs(OUT, exist_ok=True)
    for f in glob.glob(os.path.join(OUT, '*.json')):
        os.remove(f)
    all_langs = set(langs) | set(manual) | set(cache)
    index = []
    for app in sorted(all_langs):
        merged = {}
        for k in keys:
            v = manual.get(app, {}).get(k) or cache.get(app, {}).get(k)
            if v and placeholders(v) == placeholders(k):
                merged[k] = v
        if not merged:
            continue
        json.dump(merged, open(os.path.join(OUT, app + '.json'), 'w', encoding='utf-8'),
                  ensure_ascii=False, separators=(',', ':'))
        index.append(app)
        print('%-8s %3d/%d' % (app, len(merged), len(keys)))
    json.dump(sorted(index), open(os.path.join(OUT, '_languages.json'), 'w'))
    print('Toplam dil:', len(index) + 1, '(İngilizce dahil)')


if __name__ == '__main__':
    main()
