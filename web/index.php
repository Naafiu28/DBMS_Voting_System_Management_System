<?php
// On a PHP server, the same page talks to MySQL through api.php.
// On GitHub Pages there is no PHP, and index.html runs a copy of the rules in the browser.
header('Content-Type: text/html; charset=utf-8');
header("Content-Security-Policy: default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; form-action 'self'; base-uri 'self'");
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: same-origin');
echo str_replace('data-server="demo"', 'data-server="mysql"', file_get_contents(__DIR__ . '/index.html'));
