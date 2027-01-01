// SPDX-License-Identifier: GPL-3.0-only
import { expect, test } from '@playwright/test';

test('displays live synthetic A4 tuning, switches displays/settings, copies clipboard, and persists preferences', async ({ page }) => {
  await page.goto('/');
  await expect(page.getByTestId('main-display')).toBeVisible();
  await expect(page.getByTestId('note-primary')).toContainText('A');
  await expect(page.getByTestId('note-primary')).toContainText('4');
  await expect(page.getByTestId('scope-canvas')).toBeVisible();
  await expect(page.getByTestId('spectrum-canvas')).toBeVisible();
  await expect(page.getByTestId('staff-canvas')).toBeVisible();

  // Switch preset to C5 (523 Hz) and confirm note display updates to C5
  await page.getByTestId('tone-preset-523').click();
  await expect(page.getByTestId('note-primary')).toContainText('C');
  await expect(page.getByTestId('note-primary')).toContainText('5');

  // Toggle Strobe display
  await page.getByTestId('btn-toggle-strobe').click();
  await expect(page.getByTestId('strobe-canvas')).toBeVisible();

  // Toggle Filter and Downsample
  await page.getByTestId('btn-toggle-filter').click();
  await expect(page.getByTestId('filter-flags')).toContainText('LPF');

  // Open Settings, choose Quarter-comma Meantone + Dark theme, apply custom temperament
  await page.getByTestId('btn-settings').click();
  await page.getByTestId('setting-temperament').selectOption('11');
  await page.getByTestId('setting-theme').selectOption('1');
  await page.getByTestId('setting-custom-temperaments').fill('MyTest: 1,1.05,1.12,1.19,1.26,1.33,1.41,1.5,1.59,1.68,1.78,1.89');
  await page.getByTestId('btn-apply-custom-temp').click();
  await page.getByTestId('modal-close').last().click();
  await expect(page.getByTestId('temperament-banner')).toContainText('Meantone');
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');

  // Copy results triggers clipboard feedback
  await page.getByTestId('btn-copy').click();
  await expect(page.locator('.toast')).toContainText('copied');

  // Reload verifies persistence
  await page.reload();
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');
  await expect(page.getByTestId('temperament-banner')).toContainText('Meantone');

  const manifestHref = await page.locator('link[rel="manifest"]').getAttribute('href');
  expect(manifestHref).toContain('manifest');
});
