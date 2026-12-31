import sys,zipfile,openpyxl
from pathlib import Path
path=Path(sys.argv[1])
with zipfile.ZipFile(path) as z:
    assert z.testzip()==None and len(z.namelist())==6
    assert not any('external' in n or 'macro' in n for n in z.namelist())
    assert not any(b'TargetMode="External"' in z.read(n) for n in z.namelist())
wb=openpyxl.load_workbook(path,data_only=False)
sheet=wb.active
assert sheet.title=='整理结果' and sheet.freeze_panes=='A2'
assert sheet.auto_filter.ref=='A1:C'+str(sheet.max_row)
rows=list(sheet.values)
assert rows[0]==('主题','原文','来源与行号')
assert all(c.data_type=='s' and c.hyperlink is None for r in sheet for c in r)
if '--fixture' in sys.argv:
    assert rows[1]==('出行准备','旅途说明','new.txt · 行 1')
    assert rows[2]==('出行准备','茶水 & <点心>','new.txt · 行 3\nshared.md · 行 1')
    assert rows[3]==('出行准备','10:30 集合','shared.md · 行 2')
    assert rows[4]==('原样文字','=2+3','new.txt · 行 2')
    assert rows[5][1] in ('原样 _x005F_x0041_', '原样 _x0041_')
    assert len(rows)==6
print('PASS  OpenPyXL independent ZIP/OOXML validation, frozen header, filters, literal cells, no formulas, macros or external relationships,',len(rows)-1,'rows')
