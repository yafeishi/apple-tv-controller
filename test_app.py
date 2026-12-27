#!/usr/bin/env python3
import os
import unittest

import app as app_module


class AppSmokeTest(unittest.TestCase):
    def setUp(self):
        app_module.app.config.update(TESTING=True)
        self.client = app_module.app.test_client()

    def test_index_is_available(self):
        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)
        body = response.get_data(as_text=True)
        self.assertIn('Apple TV Controller', body)
        self.assertNotIn('Apple TV 控制器', body)
        self.assertIn('device-list-empty', body)

    def test_status_does_not_expose_credentials(self):
        response = self.client.get('/api/status')
        self.assertEqual(response.status_code, 200)
        payload = response.get_json()
        self.assertIn('connected', payload)
        self.assertNotIn('credentials', payload)

    def test_resource_root_contains_web_assets(self):
        self.assertTrue(os.path.isdir(os.path.join(app_module.RESOURCE_ROOT, 'templates')))
        self.assertTrue(os.path.isfile(os.path.join(app_module.RESOURCE_ROOT, 'templates', 'index.html')))
        self.assertTrue(os.path.isdir(os.path.join(app_module.RESOURCE_ROOT, 'static')))


if __name__ == '__main__':
    unittest.main()
