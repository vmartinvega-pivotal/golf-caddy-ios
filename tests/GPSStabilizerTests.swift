import Foundation

@main
struct GPSStabilizerTests {
    static func main() {
        let metre = 180 / (Double.pi * 6_371_000)
        func pt(_ m: Double, _ t: Double, _ acc: Double = 4, _ speed: Double? = nil) -> GPSFix {
            GPSFix(lat:40+m*metre,lon:-3,acc:acc,t:t,speed:speed)
        }
        func stable(_ offset: Double = 0, _ start: Double = 0) -> GPSFix {
            var f=GPSStabilizer(startedAt:start)
            precondition(f.add(pt(offset,start),now:start)==nil)
            precondition(f.add(pt(offset+1,start+1),now:start+1)==nil)
            return f.add(pt(offset-1,start+3),now:start+3)!
        }
        let start=stable(), end=stable(150,30)
        precondition(GPSStabilizer.measurement(start,end).meters==150)
        precondition(GPSStabilizer.measurement(start,end).uncertainty==6)
        precondition(GPSStabilizer.measurement(start,stable(3,30)).meters==nil)
        precondition(start.acc==4)
        do {
            var f=GPSStabilizer(startedAt:10)
            precondition(f.add(pt(100,9),now:10)==nil)
            precondition(f.add(pt(0,10),now:14)==nil)
            precondition(f.add(pt(0,11,20),now:11)==nil)
            precondition(f.add(pt(0,12),now:12)==nil)
            precondition(f.add(pt(0,12),now:12)==nil)
            precondition(f.samples.count==1)
            precondition(f.add(pt(0,13),now:13)==nil)
            precondition(f.add(pt(0,14),now:14)==nil)
            precondition(f.add(pt(0,15),now:15) != nil)
        }
        do {
            var f=GPSStabilizer(startedAt:0)
            for t in 0...6 { precondition(f.add(pt(Double(2*t),Double(t),4,1.3),now:Double(t))==nil) }
            for t in 7...9 { precondition(f.add(pt(150,Double(t)),now:Double(t))==nil) }
            let end=f.add(pt(150,10),now:10)!
            precondition(GPSStabilizer.distance(pt(150,10),end)<0.01)
        }
        do {
            var f=GPSStabilizer(startedAt:0)
            precondition(f.add(pt(0,0),now:0)==nil)
            precondition(f.add(pt(1,1),now:1)==nil)
            precondition(f.add(pt(35,3),now:3)==nil)
            precondition(f.add(pt(1,4),now:4)==nil)
            precondition(f.add(pt(0,5),now:5)==nil)
            precondition(f.add(pt(1,7),now:7) != nil)
        }
        do {
            var f=GPSStabilizer(startedAt:0)
            for t in 0...15 { precondition(f.add(pt(Double(t*3),Double(t)),now:Double(t))==nil) }
            precondition(f.add(pt(45,16),now:16)==nil)
        }
        print("GPS: stable, stale, duplicate, poor precision, moving, outlier, timeout, short, 150 m: OK")
    }
}
