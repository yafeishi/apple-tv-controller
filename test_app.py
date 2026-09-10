#!/usr/bin/env python3
import unittest

import app as app_module


class AppSmokeTest(unittest.TestCase):
    def setUp(self):
        app_module.app.config.update(TESTING=True)
        self.client = app_module.app.test_client()

    def test_index_is_available(self):
        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)

    def test_status_does_not_expose_credentials(self):
        response = self.client.get('/api/status')
        self.assertEqual(response.status_code, 200)
        payload = response.get_json()
        self.assertIn('connected', payload)
        self.assertNotIn('credentials', payload)


if __name__ == '__main__':
    unittest.main()
