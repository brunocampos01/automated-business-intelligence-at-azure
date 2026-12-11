import json
import re
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'scripts'))

import generate_scripts as gs

ARGS = {
    'subscription_id': '00000000-0000-0000-0000-000000000000',
    'data_source': 'oracle',
    'product_name': 'product',
    'client_name': 'clientaa',
    'location': 'brazilsouth',
    'list_admins': 'admin@company.com',
    'list_readers': 'reader@company.com, admin@company.com',
    'large_volume_table': 'fInfoProcesso',
    'column_to_split': 'id_month',
    'total_month': '12',
    'email_from': 'smtp@company.com',
    'email_to': 'admin@company.com',
    'smtp_server': 'smtp.company.com',
    'smtp_port': '587',
}


@pytest.fixture
def out(tmp_path):
    return {'runbook_output_dir': tmp_path / 'runbooks', 'tmsl_output_dir': tmp_path / 'tmsl'}


def test_to_powershell_array_single_item_is_valid():
    assert gs.to_powershell_array(['dTempo']) == "@('dTempo')"


def test_to_powershell_array_escapes_quotes():
    assert gs.to_powershell_array(["a'b", 'c']) == "@('a''b', 'c')"


def test_get_partition_names_excludes_large_table_and_sorts(tmp_path):
    for name in ('b', 'a', 'fact'):
        (tmp_path / f'{name}.sql').write_text('SELECT 1')
    assert gs.get_partition_names(tmp_path, 'fact') == ['a', 'b']


def test_get_partition_names_unknown_table_raises_clear_error(tmp_path):
    (tmp_path / 'a.sql').write_text('SELECT 1')
    with pytest.raises(gs.GenerationError, match="'fact'"):
        gs.get_partition_names(tmp_path, 'fact')


def test_users_to_tmsl_members_strips_spaces_and_blanks():
    members = json.loads(gs.users_to_tmsl_members(' a@x.com, ,b@x.com '))
    assert [m['memberName'] for m in members] == ['a@x.com', 'b@x.com']


def test_users_to_tmsl_members_empty_raises():
    with pytest.raises(gs.GenerationError):
        gs.users_to_tmsl_members(' , ')


@pytest.mark.parametrize('data_source', gs.DATA_SOURCES)
def test_generate_writes_valid_files(out, data_source):
    written = gs.generate(**{**ARGS, 'data_source': data_source}, **out)

    runbooks = sorted(p.name for p in out['runbook_output_dir'].iterdir())
    assert runbooks == sorted(f'product-clientaa-{s}' for s in gs.RUNBOOKS.values())
    assert len(written) == len(gs.RUNBOOKS) + 3

    for path in out['tmsl_output_dir'].iterdir():
        json.loads(path.read_text(encoding='utf-8'))

    for path in out['runbook_output_dir'].iterdir():
        content = path.read_text(encoding='utf-8')
        assert not re.findall(r'<[A-Z][A-Z_]+>', content), path.name
        assert 'AzureRm' not in content and 'RunAs' not in content, path.name


def test_generate_daily_runbook_partition_list(out):
    gs.generate(**ARGS, **out)
    daily = (out['runbook_output_dir'] / 'product-clientaa-daily-process-partitions-as-runbook.ps1').read_text()
    assert "$listPartitions = @('dTempo', 'dUsuario')" in daily


def test_generate_uses_data_source_name_of_template(out):
    gs.generate(**ARGS, **out)
    monthly = (out['runbook_output_dir'] / 'product-clientaa-monthly-process-partitions-as-runbook.ps1').read_text()
    assert '[String] $DataSourceName = "Name_conn"' in monthly
    assert '[int16] $TotalMonth = "12"' in monthly


def test_generate_rejects_unknown_data_source(out):
    with pytest.raises(gs.GenerationError):
        gs.generate(**{**ARGS, 'data_source': 'mysql'}, **out)


def test_generate_rejects_bad_total_month(out):
    with pytest.raises(gs.GenerationError):
        gs.generate(**{**ARGS, 'total_month': '0'}, **out)


def test_cli_returns_error_code_for_unknown_table(capsys, monkeypatch, tmp_path):
    monkeypatch.setattr(gs, 'RUNBOOK_OUTPUT_DIR', tmp_path)
    argv = []
    for key, value in {**ARGS, 'large_volume_table': 'nope'}.items():
        argv += [f'--{key}', value]
    assert gs.main(argv) == 1
    assert "large_volume_table 'nope'" in capsys.readouterr().err


def test_cli_accepts_legacy_misspelled_subscription_flag():
    args = gs.parse_args(['--subscritpion_id', 'x', '--product_name', 'p', '--client_name', 'c',
                          '--list_admins', 'a', '--list_readers', 'r', '--large_volume_table', 't',
                          '--column_to_split', 'c', '--email_from', 'f', '--email_to', 't',
                          '--smtp_server', 's'])
    assert args.subscription_id == 'x'


def test_cli_reads_options_from_environment(monkeypatch):
    for key, value in ARGS.items():
        monkeypatch.setenv(f'GENERATE_{key.upper()}', value)
    args = gs.parse_args([])
    assert args.list_readers == 'reader@company.com, admin@company.com'
    assert args.client_name == 'clientaa'


def test_cli_argument_overrides_environment(monkeypatch):
    for key, value in ARGS.items():
        monkeypatch.setenv(f'GENERATE_{key.upper()}', value)
    assert gs.parse_args(['--client_name', 'other']).client_name == 'other'
