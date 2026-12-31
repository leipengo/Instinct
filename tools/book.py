"""OOXML parts shared by the two native writers. No formulas, links, macros or remote resources."""
import json
from pathlib import Path
ns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
rel="http://schemas.openxmlformats.org/officeDocument/2006/relationships"
rroot="http://schemas.openxmlformats.org/package/2006/relationships"
typ="application/vnd.openxmlformats-officedocument.spreadsheetml."
parts={
"[Content_Types].xml":f'''<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="{typ}sheet.main+xml"/>
<Override PartName="/xl/styles.xml" ContentType="{typ}styles+xml"/>
<Override PartName="/xl/worksheets/sheet1.xml" ContentType="{typ}worksheet+xml"/>
</Types>''',
"_rels/.rels":f'''<Relationships xmlns="{rroot}"><Relationship Id="rId1" Type="{rel}/officeDocument" Target="xl/workbook.xml"/></Relationships>''',
"xl/workbook.xml":f'''<workbook xmlns="{ns}" xmlns:r="{rel}"><sheets><sheet name="整理结果" sheetId="1" r:id="rId1"/></sheets></workbook>''',
"xl/_rels/workbook.xml.rels":f'''<Relationships xmlns="{rroot}">
<Relationship Id="rId1" Type="{rel}/worksheet" Target="worksheets/sheet1.xml"/>
<Relationship Id="rId2" Type="{rel}/styles" Target="styles.xml"/>
</Relationships>''',
"xl/styles.xml":f'''<styleSheet xmlns="{ns}">
<fonts count="3">
<font><sz val="11"/><color rgb="FF212744"/><name val="Arial"/></font>
<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Arial"/></font>
<font><b/><sz val="11"/><color rgb="FF4B43AD"/><name val="Arial"/></font>
</fonts>
<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF393476"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFEEEEFE"/><bgColor indexed="64"/></patternFill></fill></fills>
<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="4">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="49" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="left" vertical="center" indent="1"/></xf>
<xf numFmtId="49" fontId="2" fillId="3" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1" indent="1"/></xf>
<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1" indent="1"/></xf>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''',
"xl/worksheets/sheet1.xml":f'''<worksheet xmlns="{ns}">
<dimension ref="A1:C__N__"/><sheetViews><sheetView workbookViewId="0" showGridLines="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>
<sheetFormatPr defaultRowHeight="28"/><cols>
<col min="1" max="1" width="31" customWidth="1"/><col min="2" max="2" width="68" customWidth="1"/><col min="3" max="3" width="46" customWidth="1"/></cols>
<sheetData>__ROWS__</sheetData><autoFilter ref="A1:C__N__"/></worksheet>'''
}
def build(path):
 Path(path).write_bytes(json.dumps(parts,ensure_ascii=False,separators=(',',':')).encode())
if __name__=='__main__':
 import sys
 build(sys.argv[1])
