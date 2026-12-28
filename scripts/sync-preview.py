"""Refresh the offline preview's form definitions from the current Lua CBI files."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def schema(app, page='common'):
    source = (ROOT / f'luci-app-{app}/luasrc/model/cbi/{app}/{page}.lua').read_text()
    tabs = dict(re.findall(r'^s:tab\("(\w+)", translate\("(.+?)"\)', source, re.M))
    fields = []
    for block in re.split(r'^o = s:', source, flags=re.M)[1:]:
        match = re.match(r'(?:tab)?option\((?:"(\w+)", )?(\w+), "(\w+)", (.*)', block, re.S)
        tab, kind, key, body = match.groups()
        head = re.split(r'\n(?=\S)', body)[0]
        texts = re.findall(r'translate\("([^"\n]*)"\)', head)
        title = ' - '.join(texts) if head.startswith('"%s') else texts[0]
        field = dict(tab=tab, kind=kind, key=key, title=title)
        if len(texts) > 1 and not head.startswith('"%s'):
            field['help'] = re.sub('<[^>]*>', '', texts[1].replace('<br/>', ' '))
        for attr, value in re.findall(r'''^o\.(placeholder|default|enabled|disabled|datatype)\s*=\s*["']([^"']*)''', block, re.M):
            field[attr] = value
        if 'o.password = true' in block or re.search('password|secretKey', key, re.I):
            field['password'] = True
        choices = re.findall(r'^o:value\("([^"]*)"(?:, translate\("([^"]*)"\))?', block, re.M)
        if choices:
            field['choices'] = choices
        conditions = []
        for dep in re.findall(r'^o:depends\((.+)\)', block, re.M):
            if dep.startswith('{'):
                conditions.append(dict(re.findall(r'(\w+)\s*=\s*"([^"]*)"', dep)))
            else:
                k, v = re.findall(r'"([^"]*)"', dep)
                conditions.append({k: v})
        if conditions:
            field['when'] = conditions
        fields.append(field)
    print(app, page, len(fields))
    return dict(tabs=tabs, fields=fields)


forms = [schema('frpc'), schema('frps'), schema('frpc', 'server-detail'), schema('frpc', 'rule-detail')]
preview = ROOT / 'docs/frp-preview.html'
html = preview.read_text()
begin = '<script id="forms" type="application/json">'
head, body = html.split(begin)
_, tail = body.split('</script>', 1)
preview.write_text(head + begin + json.dumps(forms, ensure_ascii=False).replace('<', '\u003c') + '</script>' + tail)
