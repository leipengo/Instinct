import Foundation

// ZIP STORE avoids external executables. Workbook data are only inline literal strings.
private extension Data {
    mutating func word(_ v:Int){append(UInt8(truncatingIfNeeded:v));append(UInt8(truncatingIfNeeded:v >> 8))}
    mutating func long(_ v:Int){word(v);word(v >> 16)}
    var checksum:Int{
        var c=UInt32.max
        for value in self{
            c ^= UInt32(value)
            for _ in 0..<8{c=(c >> 1) ^ ((c&1)==1 ? 0xedb88320:0)}
        }
        return Int(~c)
    }
}
enum Workbook {
    static func make(_ rows:[[String]],parts:URL?=nil)throws->Data{
        guard !rows.isEmpty,rows.count<=120,rows.allSatisfy({$0.count==3}),
              let path=parts ?? Bundle.main.url(forResource:"book",withExtension:"json"),
              let templates=try JSONSerialization.jsonObject(with:Data(contentsOf:path)) as? [String:String],
              templates.count==6 else{throw TakeError.save}
        var cells=""
        let table=[["主题","原文","来源与行号"]]+rows
        for (i,row) in table.enumerated(){
            let height=i==0 ? 32:min(380,30+18*max(row[0].count/13,row[1].count/30,row[2].split(separator:"\n").map{($0.count+19)/20}.reduce(0,+)-1))
            cells+="<row r=\"\(i+1)\" ht=\"\(height)\" customHeight=\"1\">"
            for (j,s) in row.enumerated(){
                if matches(s,#"[\uFFFE\uFFFF]"#) || s.utf16.count>32767{throw TakeError.format}
                let escaped=s.replacingOccurrences(of:#"_(?=[xX][0-9a-fA-F]{4}_)"#,with:"_x005F_",options:.regularExpression)
                    .replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;")
                let style=i==0 ? 1 : (j==0 ? 2:3)
                cells+="<c r=\"\(["A","B","C"][j])\(i+1)\" s=\"\(style)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">"+escaped+"</t></is></c>"
            }
            cells+="</row>"
        }
        var archive=Data(),index=Data()
        for name in templates.keys.sorted(){
            let file=Data(name.utf8)
            let xml=templates[name]!.replacingOccurrences(of:"__N__",with:String(table.count)).replacingOccurrences(of:"__ROWS__",with:cells)
            let body=Data(xml.utf8)
            var fields=Data()
            for n in [20,0,0,0,33]{fields.word(n)}
            fields.long(body.checksum);fields.long(body.count);fields.long(body.count)
            fields.word(file.count);fields.word(0)
            index.long(0x02014b50);index.word(20);index.append(fields)
            index.word(0);index.word(0);index.word(0);index.long(0);index.long(archive.count);index.append(file)
            archive.long(0x04034b50);archive.append(fields);archive.append(file);archive.append(body)
        }
        let offset=archive.count
        archive.append(index);archive.long(0x06054b50);archive.word(0);archive.word(0)
        archive.word(templates.count);archive.word(templates.count);archive.long(index.count);archive.long(offset);archive.word(0)
        return archive
    }
}
