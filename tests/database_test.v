module tests

import db.sqlite
import os

fn check_database(rule string, validate fn (sqlite.DB) ![]string) ! {
	path := os.join_path(@VMODROOT, 'taubinha.sqlite')
	mut db := sqlite.connect_full(path, [.readonly], '') or {
		return error('Falha ao abrir ${path} para leitura. ${err}')
	}
	defer {
		db.close() or { panic(err) }
	}
	issues := validate(db)!
	assert issues.len == 0, failure_message(rule, path, issues)
}

fn failure_message(rule string, path string, issues []string) string {
	limit := if os.getenv('TIDE_VERBOSE') == '1' { issues.len } else { 5 }
	sample := issues#[..limit].join('\n')
	hint := if issues.len > limit { '\nUse TIDE_VERBOSE=1 para listar todas.' } else { '' }
	return '${rule} com ${issues.len} falhas em ${path}\n${sample}${hint}'
}

fn test_harbors_have_geolocation() ! {
	check_database('Geolocalização', location_issues)!
}

fn test_harbors_have_all_twelve_months() ! {
	check_database('Meses', month_issues)!
}

fn test_months_have_all_calendar_days() ! {
	check_database('Dias', day_issues)!
}

fn test_days_have_at_least_two_hour_records() ! {
	check_database('Horários', hour_issues)!
}
