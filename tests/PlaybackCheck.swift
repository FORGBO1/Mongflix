
// This extension is compiled only into the simulator test bundle.
#if MONGFLIX_PLAYBACK_TEST && targetEnvironment(simulator)
extension MongflixViewController {
    func checkPlayback() {
        let report = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("player-check.txt")
        func record(_ message: String) {
            try? message.write(to: report, atomically: true, encoding: .utf8)
        }

        let start = #"""
        (() => {
          for (const digit of PASSCODE) document.querySelector('[data-digit="'+digit+'"]').click();
          setTimeout(() => {
            const testMovie = {name:'Big Buck Bunny',kind:'movie',id:'tt1254207'};
            openTitle(testMovie,document.getElementById('home'));
            const movie = document.getElementById('frame');
            if (movie) movie.addEventListener('load', () => movie.dataset.loaded='true');
          },2300);
          return true;
        })()
        """#
        let state = #"""
        (() => {
          const f=document.getElementById('frame');
          if (!f) return 'no-frame';
          if (f.hasAttribute('sandbox')) return 'sandboxed';
          if (f.dataset.playing==='true') return 'playing';
          if (/^[0-9]{3}$/.test(f.dataset.httpStatus)) return 'http-'+f.dataset.httpStatus;
          return f.dataset.loaded==='true' ? 'loaded' : 'waiting';
        })()
        """#
        func poll(_ remaining: Int) {
            appView.evaluateJavaScript(state) { value, _ in
                let phase = value as? String ?? "unavailable"
                if phase == "playing" || remaining == 0 {
                    record(phase)
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now()+1) { poll(remaining-1) }
            }
        }
        appView.evaluateJavaScript(start) { _, error in
            if error == nil { poll(40) } else { record("startup-error") }
        }
    }
}
#endif
