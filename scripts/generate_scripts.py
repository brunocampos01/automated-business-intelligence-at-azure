"""
Generate the client-specific PowerShell runbooks and TMSL scripts.

Templates live in ``scripts/runbooks`` and ``scripts/tmsl_mp``. Placeholders
such as ``<PRODUCT_NAME>`` are replaced with the values given on the command
line, and the results are written to ``azure_automation_account/runbooks`` and
``azure_analysis_services/tmsl``.
"""
import argparse
import json
import os
import re
import sys
from collections.abc import Iterable
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

RUNBOOK_TEMPLATES_DIR = ROOT / 'scripts' / 'runbooks'
TMSL_TEMPLATES_DIR = ROOT / 'scripts' / 'tmsl_mp'
RUNBOOK_OUTPUT_DIR = ROOT / 'azure_automation_account' / 'runbooks'
TMSL_OUTPUT_DIR = ROOT / 'azure_analysis_services' / 'tmsl'
PARTITIONS_DIR = ROOT / 'azure_analysis_services' / 'partitions'

DATA_SOURCES = ('oracle', 'postgresql')

# template file name (without the PRODUCT_NAME-CLIENT_NAME- prefix) -> output suffix
RUNBOOKS = {
    'create_db-as-runbook.ps1': 'create-db-as-runbook.ps1',
    'apply-roles-as-runbook.ps1': 'apply-roles-as-runbook.ps1',
    'restore-bkp-as-runbook.ps1': 'restore-bkp-as-runbook.ps1',
    'send-email-runbook.ps1': 'send-email-runbook.ps1',
    'start-stop-as-runbook.ps1': 'start-stop-as-runbook.ps1',
    'update-bkp-as-runbook.ps1': 'update-bkp-as-runbook.ps1',
    'process-large-volume-tables-as-runbook.ps1': 'process-large-volume-tables-as-runbook.ps1',
    'daily-process-partitions-as-runbook.ps1': 'daily-process-partitions-as-runbook.ps1',
    'monthly-process-partitions-as-runbook.ps1': 'monthly-process-partitions-as-runbook.ps1',
}


class GenerationError(Exception):
    """Raised when the inputs cannot produce valid scripts."""


def get_partition_names(partitions_dir: Path, partition_to_exclude: str) -> list[str]:
    """Return the partition names (``*.sql`` file stems), sorted, without the large volume table."""
    partitions = sorted(path.stem for path in partitions_dir.glob('*.sql'))
    if partition_to_exclude not in partitions:
        raise GenerationError(
            f"large_volume_table '{partition_to_exclude}' has no matching "
            f"'{partition_to_exclude}.sql' in {partitions_dir}. "
            f"Available partitions: {', '.join(partitions) or 'none'}")
    partitions.remove(partition_to_exclude)
    return partitions


def to_powershell_array(items: Iterable[str]) -> str:
    """Format items as a PowerShell array literal, e.g. ``@('a', 'b')``."""
    quoted = ("'" + item.replace("'", "''") + "'" for item in items)
    return '@(' + ', '.join(quoted) + ')'


def parse_users(list_users: str) -> list[str]:
    """Split a comma-separated list of logins, ignoring blanks and spaces."""
    return [user.strip() for user in list_users.split(',') if user.strip()]


def users_to_tmsl_members(list_users: str) -> str:
    """Format logins as the ``members`` array of a TMSL role."""
    users = parse_users(list_users)
    if not users:
        raise GenerationError('the list of users for an Analysis Services role is empty')
    return json.dumps([{'memberName': user, 'identityProvider': 'AzureAD'} for user in users])


def get_data_source_name(tmsl_template: str) -> str:
    """Return the name of the first data source declared in a create_db TMSL template."""
    match = re.search(r'"dataSources"\s*:\s*\[\s*\{[^}]*?"name"\s*:\s*"([^"]+)"', tmsl_template)
    if not match:
        raise GenerationError('no dataSources[0].name found in the create_db TMSL template')
    return match.group(1)


def replace_tags(template: str, tags: dict[str, str]) -> str:
    """Replace each ``<TAG>`` in the template with its value."""
    for tag, value in tags.items():
        template = template.replace(f'<{tag}>', value)
    return template


def read_text(path: Path) -> str:
    with open(path, mode='r', encoding='utf-8') as file:
        return file.read()


def write_text(path: Path, content: str) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path, mode='w', encoding='utf-8', newline='\n') as file:
            file.write(content)
    except OSError as error:
        raise GenerationError(f'could not write {path}: {error}') from error


def generate(subscription_id: str, data_source: str, product_name: str,
             client_name: str, location: str, list_admins: str, list_readers: str,
             large_volume_table: str, column_to_split: str, total_month: str,
             email_from: str, email_to: str, smtp_server: str, smtp_port: str,
             runbook_output_dir: Path = RUNBOOK_OUTPUT_DIR,
             tmsl_output_dir: Path = TMSL_OUTPUT_DIR,
             partitions_dir: Path = PARTITIONS_DIR) -> list[Path]:
    """Generate every TMSL and runbook file. Returns the paths written."""
    if data_source not in DATA_SOURCES:
        raise GenerationError(f"data_source must be one of {DATA_SOURCES}, got '{data_source}'")
    if not str(total_month).isdigit() or int(total_month) < 1:
        raise GenerationError(f"total_month must be a positive integer, got '{total_month}'")

    # Validate every input before writing anything
    partitions = get_partition_names(partitions_dir, large_volume_table)

    base_tags = {
        'SUBSCRIPTION_ID': subscription_id or '',
        'PRODUCT_NAME': product_name,
        'CLIENT_NAME': client_name,
        'CLIENT_NAME_LOWER': client_name.lower(),
        'LOCATION': location,
    }
    written: list[Path] = []

    # TMSL
    create_db_template = read_text(TMSL_TEMPLATES_DIR / f'create_db_{data_source}.json')
    role_tags = {
        'LIST_ADMINS_USERS': users_to_tmsl_members(list_admins),
        'LIST_READERS_USERS': users_to_tmsl_members(list_readers),
    }
    tmsl = {
        f'create_db_{data_source}.json': replace_tags(create_db_template, {**base_tags, **role_tags}),
        'role_admins.json': replace_tags(read_text(TMSL_TEMPLATES_DIR / 'role_admins.json'),
                                         {**base_tags, **role_tags}),
        'role_readers.json': replace_tags(read_text(TMSL_TEMPLATES_DIR / 'role_readers.json'),
                                          {**base_tags, **role_tags}),
    }
    for file_name, content in tmsl.items():
        json.loads(content)  # fail early on an invalid template
        path = tmsl_output_dir / file_name
        write_text(path, content)
        written.append(path)

    # Runbooks
    runbook_tags = {
        **base_tags,
        'SCRIPT_CREATE_DB': tmsl[f'create_db_{data_source}.json'],
        'SCRIPT_ROLE_ADMINS': tmsl['role_admins.json'],
        'SCRIPT_ROLE_READERS': tmsl['role_readers.json'],
        'EMAIL_FROM': email_from,
        'EMAIL_TO': email_to,
        'SMTP_SERVER': smtp_server,
        'SMTP_PORT': str(smtp_port),
        'LIST_PARTITIONS': to_powershell_array(partitions),
        'LARGE_VOLUME_TABLE': large_volume_table,
        'COLUMN_TO_SPLIT': column_to_split,
        'TOTAL_MONTH': str(total_month),
        'DATA_SOURCE_NAME': get_data_source_name(create_db_template),
    }
    for template_suffix, output_suffix in RUNBOOKS.items():
        template = read_text(RUNBOOK_TEMPLATES_DIR / f'PRODUCT_NAME-CLIENT_NAME-{template_suffix}')
        content = replace_tags(template, runbook_tags)
        leftover = re.findall(r'<[A-Z][A-Z_]+>', content)
        if leftover:
            raise GenerationError(f'unreplaced placeholders in {template_suffix}: {sorted(set(leftover))}')
        path = runbook_output_dir / f'{product_name}-{client_name}-{output_suffix}'
        write_text(path, content)
        written.append(path)

    return written


ENV_PREFIX = 'GENERATE_'


def option(name: str, default: str | None = None) -> dict:
    """argparse kwargs: the value comes from --name, else from $GENERATE_<NAME>, else default.

    Terraform passes values through environment variables: quoting arguments
    is not portable between cmd.exe and /bin/sh.
    """
    value = os.environ.get(ENV_PREFIX + name.upper(), default)
    return {'default': value} if value is not None else {'required': True}


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description='Generate the client-specific runbooks and TMSL scripts. '
                    f'Every option can also be set as an environment variable {ENV_PREFIX}<OPTION>.')
    parser.add_argument('--subscription_id', '--subscritpion_id', dest='subscription_id',
                        **option('subscription_id', ''), help='Azure subscription id')
    parser.add_argument('--data_source', choices=DATA_SOURCES, **option('data_source', 'oracle'),
                        help='Source database type of the Analysis Services model')
    parser.add_argument('--product_name', **option('product_name'), help='Product name, lower case')
    parser.add_argument('--client_name', **option('client_name'), help='Client name, lower case')
    parser.add_argument('--location', **option('location', 'brazilsouth'), help='Azure region')
    parser.add_argument('--list_admins', **option('list_admins'),
                        help='Comma-separated logins of the Analysis Services admins role')
    parser.add_argument('--list_readers', **option('list_readers'),
                        help='Comma-separated logins of the Analysis Services readers role')
    parser.add_argument('--large_volume_table', **option('large_volume_table'),
                        help='Table split into monthly partitions')
    parser.add_argument('--column_to_split', **option('column_to_split'),
                        help='Column (yyyyMM) used in the partition WHERE clause')
    parser.add_argument('--total_month', **option('total_month', '12'),
                        help='Number of months kept in Analysis Services')
    parser.add_argument('--email_from', **option('email_from'), help='Sender of the failure email')
    parser.add_argument('--email_to', **option('email_to'), help='Receiver of the failure email')
    parser.add_argument('--smtp_server', **option('smtp_server'), help='SMTP server host')
    parser.add_argument('--smtp_port', **option('smtp_port', '587'), help='SMTP server port')
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        written = generate(**vars(args))
    except GenerationError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    for path in written:
        print(f'generated {path}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
