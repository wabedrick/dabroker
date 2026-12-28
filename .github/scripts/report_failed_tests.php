<?php

// Shows the name and line of each failing backend test on the public checks
// page. The full log, with the reasons, is only shown to signed-in people.
// Usage: php report_failed_tests.php <junit report>...

$failed = [];
$found = false;

foreach (array_slice($argv, 1) as $path) {
    $xml = is_file($path) ? @simplexml_load_file($path) : false;
    if ($xml === false) {
        continue;
    }
    $found = true;
    foreach ($xml->xpath('//testcase[failure or error]') as $case) {
        $file = str_replace('\\', '/', (string) $case['file']);
        $file = preg_replace('#^.*?(?=backend/api/tests/)#', '', $file);
        $line = (int) $case['line'];
        // Prefer the line that failed over the line the test starts on.
        $trace = str_replace('\\', '/', (string) ($case->failure ?: $case->error));
        if (preg_match_all('#'.preg_quote($file, '#').':(\d+)#', $trace, $lines)) {
            $line = (int) end($lines[1]);
        }
        $failed[] = [$file, $line, basename($file, '.php').': '.$case['name']];
    }
}

$escape = fn (string $text): string => strtr($text, ['%' => '%25', "\r" => '%0D', "\n" => '%0A']);

if ($failed === []) {
    echo '::error::'.($found
        ? 'No test failed; the step stopped for another reason.'
        : 'The tests stopped before writing a report.')."\n";
    exit;
}

// GitHub shows at most ten errors for a step, so the rest share the last one.
foreach (array_slice($failed, 0, 9) as [$file, $line, $name]) {
    echo "::error file={$file},line={$line}::".$escape("Failed test - {$name}")."\n";
}
if (count($failed) > 9) {
    $rest = array_column(array_slice($failed, 9), 2);
    echo '::error::'.$escape(count($rest)." more failed tests:\n".implode("\n", $rest))."\n";
}
