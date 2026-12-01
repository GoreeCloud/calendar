import unittest
from server import target_path

class Paths(unittest.TestCase):
    def test_valid(self):
        self.assertEqual(target_path("/dav/family/calendar/event.ics"),"/family/calendar/event.ics")
    def test_invalid(self):
        for p in ("/other", "/dav/../etc", "/dav/%2e%2e/etc", "/dav/%252e%252e/etc", "/dav//other", "/dav/a?b", "/dav/a%0a", "/dav/a%5cb"):
            with self.subTest(p=p),self.assertRaises(ValueError):
                target_path(p)

if __name__ == "__main__":
    unittest.main()
