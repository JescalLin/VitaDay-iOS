// Run from the repository root on macOS. Uses the bundled dashboard with a temporary WebKit store.
import Cocoa
import WebKit

final class LayoutCheck: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let checks = """
        (() => {
          function check(test, message) { if(!test) throw Error(message); }
          function datesFit(container,count) {
            const fields=[...container.querySelectorAll("input[type=date]")];
            check(fields.length>=count,view+" missing date control");
            for(const el of fields) {
              const a=el.getBoundingClientRect(), b=el.closest("label").getBoundingClientRect();
              const c=container.getBoundingClientRect();
              check(a.width>100 && a.left>=b.left-1 && a.right<=b.right+1 &&
                b.left>=c.left && b.right<=c.right,view+" overflow at "+c.width);
            }
          }
          for(const width of [320,375,393,430]) {
            page.style.width=width+"px";
            dlg.style.width=Math.floor(width*.9)+"px";
            go("cadence");
            check(page.querySelector("#beatRate") && page.scrollWidth<=page.clientWidth+1,"cadence overflow "+width);
            go("boost");
            check(page.querySelector(".forty") && page.scrollWidth<=page.clientWidth+1,"milestone overflow "+width);
            go("coach");
            check(page.querySelector("#coachText") && page.scrollWidth<=page.clientWidth+1,"coach overflow "+width);
            act("coachMode","personal");
            check(page.querySelector("[data-k=coachPreview]") && page.scrollWidth<=page.clientWidth+1,"coach data overflow "+width);
            act("coachMode","plain");
            go("power"); datesFit(page,1);
            go("plan"); datesFit(page,1);
            go("gear"); editShoe(""); datesFit(dlg,3);
            const [a,b]=[...dlg.querySelectorAll("input[type=date]")].map(el=>el.getBoundingClientRect());
            check(a.bottom<=b.top || a.right<=b.left,"overlapping dates");
            closeBox();
          }
          go("home");
          const first=document.querySelector("[data-home=race]");
          const second=document.querySelector("[data-home=week]");
          startHold(first,{clientX:60,clientY:first.getBoundingClientRect().top+20},true);
          liftCard(hold);
          moveHold({cancelable:false},{clientX:60,clientY:second.getBoundingClientRect().bottom-4});
          dragFrame();
          endHold();
          check(orderKeys()[0]==="week","drag did not move card");
          act("hideCard","week");
          check(!document.querySelector("[data-home=week]"),"card still present");
          act("sortHome"); act("toggleCard","week"); closeBox();
          check(document.querySelector("#homeList").firstElementChild.dataset.home==="week","order lost");
          const demo={km:5,day:today,sec:1520,run:true,kind:"Outdoor run"};
          db().activities.sample=demo;
          act("runInfo","sample");
          fileIn("route",'<gpx><trk><trkseg><trkpt lat="10" lon="15"/><trkpt lat="10.1" lon="15.3"/></trkseg></trk></gpx>');
          check(dlg.querySelector("polyline"),"route missing");
          closeBox();
          for(const width of [320,375,393,430]){
            page.style.width=width+"px";
            go("boost");
            check(page.querySelector(".dailyItem") && page.querySelector(".questCard"),"task panels");
            check(page.scrollWidth<=width+1,"tasks overflow "+width);
            go("record");
            act("recordMode","feed");
            check(page.querySelector(".eventRow .gpsMap"),"missing activity route thumbnail");
            check(page.scrollWidth<=width+1,"record feed overflow "+width);
            act("recordMode","calendar");
            go("me");
            check(page.querySelector(".vitaProfile"),"VITA profile");
            go("achievements");
            for(const subpage of ["best","medals","quests"]){
              act("trophyTab",subpage);
              check(page.scrollWidth<=width+1,subpage+" width "+width);
              if(subpage==="best") check(page.querySelector(".trackMap.mini"),"best route missing");
            }
          }
          for(const source of ["Garmin","COROS"]){
            setBrand(source);
            go("watch");
            check(page.querySelector('[data-k="autoFit"]'),"missing FIT control");
            act("autoFit",source);
            check(fitEnabled(source),"FIT preference missing");
            check(page.scrollWidth<=430+1,source+" watch overflow");
          }
          return "PASS";
        })()
        """
        webView.evaluateJavaScript(checks) { result, error in
            guard result as? String == "PASS" else {
                print("Layout failure", error as Any)
                exit(1)
            }
            // Synthetic, deflated activity file, including its ZIP central directory.
            let sample = "UEsDBBQAAAAIAISuml11c66ELwAAAC4AAAAQAAAANzAxX0FDVElWSVRZLmZpdONjYGCQA2I9N88QBgYHBgYRBiYGllZGllaGhn+KXA1sFy0ZLhxU4hJIu2TJwAAAUEsBAhQDFAAAAAgAhK6aXXVzroQvAAAALgAAABAAAAAAAAAAAAAAAIABAAAAADcwMV9BQ1RJVklUWS5maXRQSwUGAAAAAAEAAQA+AAAAXQAAAAAA"
            webView.callAsyncJavaScript("return fitPoints(await activityFile(sample)).length;",
                arguments: ["sample":sample], in:nil, in:.page) { result in
                guard case .success(let count) = result, (count as? Int) == 2 else {
                    print("WebKit Garmin ZIP failure",result)
                    exit(1)
                }
                print("WebKit passed: dates at 320/375/393/430, reorder, visibility, achievements, GPS and Garmin ZIP")
                exit(0)
            }
        }
    }
}

let app = NSApplication.shared
let cfg = WKWebViewConfiguration()
cfg.websiteDataStore = .nonPersistent()
let view = WKWebView(frame:NSRect(x:0,y:0,width:430,height:844), configuration:cfg)
let delegate = LayoutCheck()
view.navigationDelegate = delegate
let html = try String(contentsOfFile:"App/Vita.html", encoding:.utf8)
view.loadHTMLString(html,baseURL:URL(string:"https://vitaday.local/"))
DispatchQueue.main.asyncAfter(deadline:.now()+30) { print("WebKit timed out"); exit(1) }
RunLoop.main.run()
