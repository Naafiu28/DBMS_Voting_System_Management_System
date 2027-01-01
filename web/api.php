<?php
declare(strict_types=1);

/*
 * The door between the page and MySQL.
 *
 * It answers two questions: who is asking, and what are they asking for.
 * Every rule about voting lives in the database (sql/04_rules.sql and
 * sql/05_procedures.sql), so nothing here decides whether a vote counts.
 */

const IDLE_SECONDS = 1200;

// A hash nobody knows the password of. Checking it when an account does not
// exist takes as long as checking a real one, so timing gives nothing away.
const NO_ACCOUNT = '$2y$10$iXOSqjpSNYWjzzBCyyMdxO6stYarJaOyZf4TakElAjI0UqxbSQ55C';

final class Refused extends RuntimeException
{
    public function __construct(string $message, public readonly int $status = 409)
    {
        parent::__construct($message);
    }
}

function reply(array $data, int $status = 200): never
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    header('X-Content-Type-Options: nosniff');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    exit;
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo !== null) {
        return $pdo;
    }
    $file = __DIR__ . '/config.php';
    $set = (is_file($file) ? require $file : []) + [
        'host' => getenv('BALLOTGUARD_HOST') ?: '127.0.0.1',
        'port' => (int) (getenv('BALLOTGUARD_PORT') ?: 3306),
        'database' => 'voting_db',
        'user' => 'ballotguard',
        'password' => 'ballotguard',
    ];
    try {
        $pdo = new PDO(
            "mysql:host={$set['host']};port={$set['port']};dbname={$set['database']};charset=utf8mb4",
            $set['user'],
            $set['password'],
            [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
                PDO::ATTR_TIMEOUT => 5,
            ]
        );
    } catch (PDOException $e) {
        error_log('BallotGuard cannot reach MySQL: ' . $e->getMessage());
        throw new Refused('The page cannot reach MySQL. Start it, run sql/install.sql, and check web/config.php.', 503);
    }
    return $pdo;
}

/** Runs one statement with its values kept apart from the SQL, and returns every row. */
function rows(string $sql, array $values = []): array
{
    $statement = db()->prepare($sql);
    $statement->execute($values);
    $rows = $statement->columnCount() > 0 ? $statement->fetchAll() : [];
    while ($statement->nextRowset()) {
        // a CALL sends one more, empty result that has to be read
    }
    $statement->closeCursor();
    return $rows;
}

function call(string $procedure, array $values): array
{
    return rows("CALL {$procedure}(" . implode(', ', array_fill(0, count($values), '?')) . ')', $values);
}

function utc(?string $datetime): ?string
{
    return $datetime === null ? null : str_replace(' ', 'T', substr($datetime, 0, 19)) . 'Z';
}

function text(array $input, string $key, int $max): string
{
    $value = $input[$key] ?? '';
    if (!is_string($value)) {
        throw new Refused("\"{$key}\" has to be text", 400);
    }
    $value = trim($value);
    if (mb_strlen($value) > $max) {
        throw new Refused("\"{$key}\" can have {$max} characters at most", 400);
    }
    return $value;
}

function number(array $input, string $key): int
{
    $value = filter_var($input[$key] ?? null, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
    if ($value === false || $value === null) {
        throw new Refused("\"{$key}\" has to be a number", 400);
    }
    return $value;
}

function moment(array $input, string $key): ?string
{
    try {
        $value = text($input, $key, 40);
        return $value === '' ? null
            : (new DateTimeImmutable($value, new DateTimeZone('UTC')))->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
    } catch (Refused $e) {
        throw $e;
    } catch (Exception) {
        return null;
    }
}

function voter(): int
{
    return $_SESSION['voter'] ?? throw new Refused('Sign in with your student ID first', 401);
}

function officer(): int
{
    return $_SESSION['officer'] ?? throw new Refused('Sign in as an officer first', 401);
}

function sign_in(string $account, array $found, string $password): array
{
    $right = password_verify($password, $found[0]['password_hash'] ?? NO_ACCOUNT);
    if (!$right || $found === []) {
        call('note_login_failure', [$account]);
        throw new Refused('That ID and password don\'t match', 401);
    }
    call('clear_login_failures', [$account]);
    session_regenerate_id(true);
    unset($found[0]['password_hash']);
    return $found[0];
}

// What the page can read --------------------------------------------------------

function election(array $row): array
{
    return [
        'id' => (int) $row['election_id'],
        'title' => $row['title'],
        'description' => $row['description'],
        'opens' => utc($row['opens_at']),
        'closes' => utc($row['closes_at']),
        'state' => $row['state'],
        'papers' => (int) $row['papers'],
        'voted' => (int) $row['voted'],
        'can_vote' => (int) $row['can_vote'],
    ];
}

function papers(int $election): array
{
    $papers = [];
    foreach (rows('SELECT * FROM v_papers WHERE election_id = ? ORDER BY paper_order, is_none, candidate_id', [$election]) as $row) {
        $papers[$row['position_id']] ??= ['id' => (int) $row['position_id'], 'title' => $row['position_title'], 'lines' => []];
        $papers[$row['position_id']]['lines'][] = [
            'id' => (int) $row['candidate_id'],
            'symbol' => $row['symbol_code'],
            'name' => $row['candidate_name'],
            'dept' => $row['dept_code'],
            'pledge' => $row['pledge'],
            'none' => (bool) $row['is_none'],
        ];
    }
    return array_values($papers);
}

function find_election(int $id, bool $drafts = false): array
{
    $found = rows('SELECT * FROM v_elections WHERE election_id = ?', [$id]);
    if ($found === [] || ($found[0]['state'] === 'DRAFT' && !$drafts)) {
        throw new Refused('There is no such election', 404);
    }
    return election($found[0]);
}

function me(): ?array
{
    if (isset($_SESSION['voter'])) {
        return [
            'kind' => 'student',
            'code' => $_SESSION['code'],
            'name' => $_SESSION['name'],
            'checked' => $_SESSION['checked'],
            'voted' => array_map(fn ($row) => (int) $row['election_id'], call('voted_in', [$_SESSION['voter']])),
        ];
    }
    if (isset($_SESSION['officer'])) {
        return ['kind' => 'officer', 'username' => $_SESSION['code'], 'name' => $_SESSION['name'], 'chief' => $_SESSION['chief']];
    }
    return null;
}

$read = [
    'hello' => fn () => [
        'me' => me(),
        'elections' => array_map(election(...), rows("SELECT * FROM v_elections WHERE state <> 'DRAFT' ORDER BY opens_at DESC, election_id DESC")),
        'departments' => rows('SELECT dept_code AS code, name FROM departments ORDER BY name'),
        'symbols' => rows("SELECT symbol_code AS code, name FROM symbols WHERE symbol_code <> 'none' ORDER BY name"),
    ],

    'papers' => fn (array $in) => [
        'election' => find_election(number($in, 'election'), isset($_SESSION['officer'])),
        'papers' => papers(number($in, 'election')),
    ],

    'results' => function (array $in): array {
        $election = find_election(number($in, 'election'));
        if ($election['state'] !== 'CLOSED') {
            throw new Refused('The box stays shut until voting has ended');
        }
        $papers = [];
        foreach (rows('SELECT * FROM v_results WHERE election_id = ? ORDER BY paper_order, is_none, candidate_id', [$election['id']]) as $row) {
            $papers[$row['position_id']] ??= ['id' => (int) $row['position_id'], 'title' => $row['position_title'], 'papers' => (int) $row['papers'], 'lines' => []];
            $papers[$row['position_id']]['lines'][] = [
                'id' => (int) $row['candidate_id'],
                'symbol' => $row['symbol_code'],
                'name' => $row['candidate_name'],
                'dept' => $row['dept_code'],
                'none' => (bool) $row['is_none'],
                'votes' => (int) $row['votes'],
                'outcome' => $row['outcome'],
            ];
        }
        return ['election' => $election, 'papers' => array_values($papers), 'departments' => departments($election['id'])];
    },

    'desk' => function (): array {
        officer();
        $elections = array_map(election(...), rows('SELECT * FROM v_elections ORDER BY opens_at DESC, election_id DESC'));
        foreach ($elections as &$election) {
            $election['ballot'] = papers($election['id']);
            $election['box'] = array_map(
                fn ($row) => ['title' => $row['position_title'], 'signatures' => (int) $row['signatures'], 'papers' => (int) $row['papers']],
                rows('SELECT * FROM v_box_check WHERE election_id = ? ORDER BY paper_order', [$election['id']])
            );
            $election['departments'] = departments($election['id']);
        }
        unset($election);
        $check = rows('SELECT * FROM v_audit_check')[0];
        return [
            'elections' => $elections,
            'students' => array_map(fn ($row) => [
                'id' => (int) $row['voter_id'],
                'code' => $row['student_code'],
                'name' => $row['full_name'],
                'email' => $row['email'],
                'dept' => $row['dept_code'],
                'checked' => $row['verified_at'] !== null,
            ], rows('SELECT * FROM v_register ORDER BY student_code')),
            'log' => array_map(fn ($row) => [
                'id' => (int) $row['entry_id'],
                'at' => utc($row['happened_at']),
                'actor' => $row['actor'],
                'event' => $row['event'],
                'detail' => $row['detail'],
                'intact' => (bool) $row['intact'],
            ], rows('SELECT * FROM v_audit ORDER BY entry_id DESC LIMIT 60')),
            'check' => [
                'written' => (int) $check['written'],
                'found' => (int) $check['found'],
                'broken' => (int) $check['broken'],
                'end_matches' => (bool) $check['end_matches'],
                'seal' => $check['seal'],
            ],
        ];
    },
];

function departments(int $election): array
{
    return array_map(
        fn ($row) => ['code' => $row['dept_code'], 'name' => $row['department'], 'can_vote' => (int) $row['can_vote'], 'voted' => (int) $row['voted']],
        rows('SELECT * FROM v_turnout_by_department WHERE election_id = ? ORDER BY dept_code', [$election])
    );
}

// What the page can do ----------------------------------------------------------

$write = [
    'sign-in' => function (array $in): array {
        $code = text($in, 'code', 20);
        $voter = sign_in("student {$code}", call('voter_login', [$code]), text($in, 'password', 200));
        $_SESSION = ['voter' => (int) $voter['voter_id'], 'code' => $voter['student_code'], 'name' => $voter['full_name'], 'checked' => (bool) $voter['checked'], 'seen' => time()];
        return ['me' => me()];
    },

    'officer-sign-in' => function (array $in): array {
        $name = text($in, 'username', 40);
        $officer = sign_in("officer {$name}", call('officer_login', [$name]), text($in, 'password', 200));
        $_SESSION = ['officer' => (int) $officer['officer_id'], 'code' => $officer['username'], 'name' => $officer['full_name'], 'chief' => $officer['role'] === 'CHIEF', 'seen' => time()];
        return ['me' => me()];
    },

    'sign-out' => function (): array {
        $_SESSION = [];
        session_regenerate_id(true);
        return ['me' => null];
    },

    'register' => function (array $in): array {
        $password = $in['password'] ?? '';
        if (!is_string($password) || mb_strlen($password) < 8) {
            throw new Refused('The password needs at least 8 characters');
        }
        if (strlen($password) > 72) {
            throw new Refused('The password can have 72 characters at most');
        }
        call('register_voter', [text($in, 'code', 20), text($in, 'name', 80), text($in, 'email', 120), text($in, 'dept', 8), password_hash($password, PASSWORD_BCRYPT)]);
        return ['registered' => text($in, 'code', 20)];
    },

    'vote' => function (array $in): array {
        $choices = $in['choices'] ?? null;
        if (!is_array($choices) || !array_is_list($choices) || array_filter($choices, fn ($id) => !is_int($id)) !== []) {
            throw new Refused('Put exactly one mark on every paper');
        }
        call('cast_ballot', [voter(), number($in, 'election'), json_encode($choices)]);
        return ['me' => me()];
    },

    'check-student' => fn (array $in) => done(call('check_student', [officer(), number($in, 'student')])),
    'new-election' => fn (array $in) => made(call('new_election', [officer(), text($in, 'title', 120), text($in, 'description', 400), moment($in, 'opens'), moment($in, 'closes')])),
    'new-position' => fn (array $in) => made(call('new_position', [officer(), number($in, 'election'), text($in, 'title', 80)])),
    'new-candidate' => fn (array $in) => made(call('new_candidate', [officer(), number($in, 'position'), text($in, 'code', 20), text($in, 'symbol', 16), text($in, 'pledge', 160)])),
    'remove-position' => fn (array $in) => done(call('remove_position', [officer(), number($in, 'position')])),
    'remove-candidate' => fn (array $in) => done(call('remove_candidate', [officer(), number($in, 'candidate')])),
    'publish' => fn (array $in) => done(call('publish_election', [officer(), number($in, 'election')])),
    'withdraw' => fn (array $in) => done(call('withdraw_election', [officer(), number($in, 'election')])),
    'delete-election' => fn (array $in) => done(call('delete_election', [officer(), number($in, 'election')])),
];

function done(array $rows): array
{
    return ['done' => true];
}

function made(array $rows): array
{
    return ['id' => (int) $rows[0]['id']];
}

// One request -------------------------------------------------------------------

ini_set('session.use_strict_mode', '1');
session_name('ballotguard');
session_set_cookie_params([
    'httponly' => true,
    'samesite' => 'Strict',
    'secure' => ($_SERVER['HTTPS'] ?? 'off') !== 'off',
]);

try {
    session_start();
    if (isset($_SESSION['seen']) && time() - $_SESSION['seen'] > IDLE_SECONDS) {
        $_SESSION = []; // someone walked away from the booth
        session_regenerate_id(true);
    }
    if (isset($_SESSION['seen'])) {
        $_SESSION['seen'] = time();
    }

    $action = is_string($_GET['do'] ?? null) ? $_GET['do'] : '';

    if ($_SERVER['REQUEST_METHOD'] === 'GET' && isset($read[$action])) {
        reply($read[$action]($_GET));
    }
    if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($write[$action])) {
        // Another site can't add this header to a request, so it can't vote for you.
        if (($_SERVER['HTTP_X_BALLOTGUARD'] ?? '') !== '1') {
            throw new Refused('This request did not come from the voting page', 403);
        }
        $input = json_decode(file_get_contents('php://input') ?: '{}', true);
        reply($write[$action](is_array($input) ? $input : []));
    }
    throw new Refused('There is nothing here', 404);
} catch (Refused $e) {
    reply(['error' => $e->getMessage()], $e->status);
} catch (PDOException $e) {
    if (($e->errorInfo[0] ?? '') === '45000') {
        reply(['error' => $e->errorInfo[2]], 409); // a rule in the database said no
    }
    error_log('BallotGuard: ' . $e->getMessage());
    reply(['error' => 'The database could not do that. The PHP error log says why.'], 500);
}
