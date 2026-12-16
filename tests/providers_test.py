import datetime as dt
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import providers

def epoch(s):
    return int(dt.datetime.fromisoformat(s).timestamp())

NOW = epoch("2030-12-31T23:40:00-05:00")

class TestProviders(unittest.TestCase):
    def test_claude_rollover(self):
        source = """Current session
▎   0% used
Resets 12:30am (America/New_York) · 5h
Current week (all models)
██   55% used
Resets Jan 2 at 7am (America/New_York) · day 6 of 7
Current week (Fable)
██   100% used
Resets Jan 2 at 7am (America/New_York)
"""
        got = providers.parse_claude(source,NOW)
        self.assertEqual(got['claude']['windows'],[
            dict(minutes=300, left=100, reset=epoch("2031-01-01T00:30:00-05:00")),
            dict(minutes=10080,left=45,reset=epoch("2031-01-02T07:00:00-05:00"))])
        self.assertEqual(got['fable']['windows'][0]['left'],0)
        self.assertEqual(providers.parse_claude("Loading usage data",NOW),{})
        self.assertEqual(providers.parse_claude("Current session\n3% used\nResets 6pm (America/New_York)", NOW),{})

    def test_agy(self):
        w = dict(window="weekly",remaining_fraction=.982,reset_time="2031-01-01T20:00:00Z")
        raw = {"command":{"data":{"groups":[
          dict(name="Gemini Models",buckets=[w,dict(w,window="5h",disabled=True),dict(w,window="daily",reset_time="bad")]),
          dict(name="Claude and GPT models",buckets=[dict(w,remaining_fraction=0)]),
          dict(name="Unidentified",buckets=[w])
        ]}}}
        got = providers.parse_agy(raw,NOW)
        self.assertEqual(set(got),{"gemini","partner"})
        self.assertEqual(len(got['gemini']['windows']),1)
        self.assertEqual(got['gemini']['windows'][0]['left'],98.2)
        self.assertEqual(got['partner']['windows'][0]['left'],0)
        self.assertEqual(providers.parse_agy(raw,NOW+86400),{})

    def test_claude_local_count(self):
        with tempfile.TemporaryDirectory() as d, patch.object(providers, 'HOME',Path(d)):
            root = Path(d)/'.claude/projects/test'
            root.mkdir(parents=True)
            def line(n,day):
                return json.dumps(dict(type='assistant',requestId='one',
                    timestamp=day.astimezone().isoformat(),message=dict(id='m1',usage=dict(
                    input_tokens=50,output_tokens=n,cache_creation_input_tokens=20,cache_read_input_tokens=10))))
            now = dt.datetime.now()
            (root/'session.jsonl').write_text('\n'.join([line(100,now-dt.timedelta(days=1)),line(10,now),line(20,now)]))
            self.assertEqual(providers.claude_tokens(),{'claudeTokens':100, 'claudeCachedTokens':10})
            # Old or invalid metadata must not turn a missing breakdown into zero cache use.
            for value in (None, -1):
                sample = json.loads(line(20,now))
                sample['message']['usage']['cache_read_input_tokens'] = value
                (root/'session.jsonl').write_text(json.dumps(sample))
                self.assertEqual(providers.claude_tokens(),{'claudeTokens':90})

if __name__ == "__main__":
    unittest.main()
