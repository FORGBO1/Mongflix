"""Check the configured service connection with Blender's open film Big Buck Bunny.
A successful document response alone does not establish video playback.
"""
from urllib.request import urlopen
from urllib.parse import urlsplit
from urllib.error import HTTPError, URLError

for label, url in [
    ('Catalog', 'https://v3-cinemeta.strem.io/meta/movie/tt1254207.json'),
    ('Player', 'https://player.vidfast.vc/movie/tt1254207?autoPlay=true'),
]:
    try:
        with urlopen(url, timeout=12) as response:
            print(label, urlsplit(response.url).hostname, response.status, response.headers.get_content_type())
    except HTTPError as err:
        print('::warning::'+label+' returned HTTP '+str(err.code))
    except (URLError, TimeoutError, OSError) as err:
        print('::warning::'+label+' connection failed ('+type(err).__name__+')')
