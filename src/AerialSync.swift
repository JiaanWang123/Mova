import Foundation
import AVFoundation
import AppKit
import CryptoKit
import Darwin
typealias Row = [String:Any]
let fm = FileManager.default
let support = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
let backend = try Backend.load()
let work = support.appendingPathComponent("Mova/sync")
let root = support.appendingPathComponent(backend.library)
let apple = support.appendingPathComponent("com.apple.wallpaper/aerials")
let src = apple.appendingPathComponent("videos")
let manifest = root.appendingPathComponent("library.json")
let ledger = work.appendingPathComponent("seen.json")
enum Failure: Error {case invalid, busy, changed}
func info(_ u:URL) -> stat? {
    var s = stat()
    guard lstat(u.path,&s)==0, (s.st_mode & S_IFMT)==S_IFREG, s.st_size>0 else {return nil}
    return s
}
func key(_ s:stat)->String { "\(s.st_dev):\(s.st_ino):\(s.st_size):\(s.st_mtimespec.tv_sec):\(s.st_mtimespec.tv_nsec)" }
func video(_ u:URL,_ size:Int64) throws ->String {
    let f=try FileHandle(forReadingFrom:u); defer {try? f.close()}
    // Only accept complete, self-contained QuickTime/MP4 containers.
    var pos:UInt64=0, movie=false, media=false
    while pos<UInt64(size) {
        try f.seek(toOffset:pos)
        guard let b=try f.read(upToCount:16),b.count>=8 else {throw Failure.invalid}
        var n=b.prefix(4).reduce(UInt64(0)) { $0<<8 | UInt64($1) }
        let kind=String(decoding:b[4..<8],as:UTF8.self)
        if n==1 && b.count==16 { n=b[8...].reduce(UInt64(0)) { $0<<8 | UInt64($1) } }
        if n==0 {n=UInt64(size)-pos}
        guard n>=8,n<=UInt64(size)-pos else {throw Failure.invalid}
        movie = movie || kind=="moov"; media = media || kind=="mdat"; pos+=n
    }
    guard movie && media else {throw Failure.invalid}
    let chunk=1048576
    var hash=SHA256()
    hash.update(data:withUnsafeBytes(of:UInt64(size).bigEndian){Data($0)})
    try f.seek(toOffset:0);hash.update(data:try f.read(upToCount:chunk) ?? Data())
    if size>chunk { try f.seek(toOffset:UInt64(max(Int64(chunk),size-Int64(chunk))));hash.update(data:try f.readToEnd() ?? Data()) }
    return hash.finalize().map{String(format:"%02x",$0)}.joined()
}
func rows() throws -> (Data,Row,[Row]) {
    let data=try Data(contentsOf:manifest)
    guard let json=try JSONSerialization.jsonObject(with:data) as? Row,let entries=json["wallpapers"] as? [Row],entries.allSatisfy({$0["id"] is String && $0["file"] is String}) else {throw Failure.invalid}
    return (data,json,entries)
}
func run() throws {
    guard fm.fileExists(atPath:backend.app),fm.fileExists(atPath:manifest.path) else{throw Failure.invalid}
    guard fm.fileExists(atPath:src.path) else {
        print("No downloaded Apple aerials. Local video import is available.")
        return
    }
    if CommandLine.arguments.contains("--inspect") {
        let items = try rows().2
        let ids = Set(try fm.contentsOfDirectory(at:src,includingPropertiesForKeys:nil).compactMap { info($0).map(key) })
        let linked = items.filter { row in
            guard let name=row["file"] as? String, let item=info(root.appendingPathComponent(name)) else {return false}
            return ids.contains(key(item))
        }
        print("Library entries:",items.count,"hard-linked to Apple:",linked.count)
        return
    }
    let lock=open(work.appendingPathComponent("sync.lock").path,O_CREAT|O_RDWR,0o600)
    guard lock>=0,flock(lock,LOCK_EX|LOCK_NB)==0 else{return}
    defer {close(lock)}
    let old=(try? Data(contentsOf:ledger)) ?? Data()
    var seen=(try? JSONDecoder().decode([String:String].self,from:old)) ?? [:]
    let current=try rows().2
    let known=Set(current.compactMap{ ($0["file"] as? String).flatMap{ info(root.appendingPathComponent($0)).map(key) } })
    var pending=[(URL,String)]()
    for u in try fm.contentsOfDirectory(at:src,includingPropertiesForKeys:nil).sorted(by:{$0.path<$1.path}) {
        let name=u.lastPathComponent
        guard ["mov","mp4","m4v"].contains(u.pathExtension.lowercased()),UUID(uuidString:u.deletingPathExtension().lastPathComponent) != nil,let s=info(u) else {continue}
        if known.contains(key(s)){seen[name]=key(s);continue}
        if seen[name] != key(s) {pending.append((u,key(s)))}
    }
    if !pending.isEmpty {sleep(5)}
    let limit=CommandLine.arguments.contains("--stage") ? 8 : Int.max
    var added=0
    for (u,k) in pending where added<limit {
        guard let s=info(u),key(s)==k else {continue}
        do {
            let fp=try video(u,s.st_size)
            let asset=AVURLAsset(url:u)
            guard asset.isPlayable,let track=asset.tracks(withMediaType:.video).first,asset.duration.seconds.isFinite,asset.duration.seconds>0,track.nominalFrameRate>0 else {continue}
            let stem=u.deletingPathExtension().lastPathComponent
            var image=NSImage(contentsOf:apple.appendingPathComponent("thumbnails/"+stem+".png"))
            if image==nil {
                let gen=AVAssetImageGenerator(asset:asset);gen.maximumSize=CGSize(width:720,height:480)
                image=NSImage(cgImage:try gen.copyCGImage(at:.zero,actualTime:nil),size:.zero)
            }
            guard let data=image?.tiffRepresentation,let jpeg=NSBitmapImageRep(data:data)?.representation(using:.jpeg,properties:[.compressionFactor:0.85]) else {continue}
            let fd=open(root.appendingPathComponent(".library.lock").path,O_CREAT|O_RDWR,0o600)
            guard fd>=0 else{throw Failure.busy};defer{close(fd)}
            guard flock(fd,LOCK_EX|LOCK_NB)==0 else{throw Failure.busy}
            var (before,doc,items)=try rows()
            if items.contains(where:{$0["sourceFingerprint"] as? String==fp}) {seen[u.lastPathComponent]=k;continue}
            let id=UUID().uuidString.lowercased()
            let file="Masters/"+id+".mov",thumb="Thumbnails/"+id+".jpg"
            let dest=root.appendingPathComponent(file), t=root.appendingPathComponent(thumb)
            guard info(u).map(key)==k else{throw Failure.changed}
            let entry:Row=["id":id,"title":"Apple 航拍 · "+String(stem.prefix(4)),"file":file,"thumbnail":thumb,"width":Int(track.naturalSize.width),"height":Int(track.naturalSize.height),"fps":track.nominalFrameRate,"duration":asset.duration.seconds,"category":"My Videos","sizeBytes":s.st_size,"liked":false,"dateAdded":ISO8601DateFormatter().string(from:Date()),"sourceFingerprint":fp]
            items.append(entry);doc["wallpapers"]=items
            let out=try JSONSerialization.data(withJSONObject:doc,options:[.prettyPrinted,.sortedKeys])
            try before.write(to:work.appendingPathComponent("library-previous.json"),options:.atomic)
            guard link(u.path,dest.path)==0 else{throw Failure.invalid}
            do {
                try jpeg.write(to:t,options:.atomic)
                guard info(dest).map(key)==k,try Data(contentsOf:manifest)==before else {throw Failure.changed}
                try out.write(to:manifest,options:.atomic)
            } catch {try? fm.removeItem(at:dest);try? fm.removeItem(at:t);throw error}
            added+=1;seen[u.lastPathComponent]=k;print("Linked",stem)
        } catch {print("Deferred",u.lastPathComponent,error)}
    }
    let encoder=JSONEncoder();encoder.outputFormatting = [.sortedKeys]
    let record=try encoder.encode(seen)
    if old != record {try record.write(to:ledger,options:.atomic)}
    print("Added",added,"Pending at start",pending.count)
}
try run()
