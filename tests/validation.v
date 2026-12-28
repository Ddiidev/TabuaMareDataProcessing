module tests

import db.sqlite
import time

const minimum_daily_hours = 2

fn location_issues(db sqlite.DB) ![]string {
	rows := db.exec("SELECT p.id_harbor_state, p.year, EXISTS (
			SELECT 1 FROM geo_location g
			WHERE g.data_mare_id = p.id AND trim(g.lat) <> '' AND trim(g.lng) <> ''
		) AS located
		FROM data_mare p ORDER BY p.year, p.id_harbor_state")!
	if rows.len == 0 {
		return ['Nenhum porto disponível para validação em data_mare']
	}
	mut issues := []string{}
	for row in rows {
		if row.get_int('located') == 0 {
			issues << '${row.get_string('id_harbor_state')} ${row.get_int('year')} sem geolocalização completa'
		}
	}
	return issues
}

// A contagem total pode esconder um número ausente e outro duplicado.
fn sequence_issues(values string, last int, prefix string, unit string) []string {
	mut counts := map[int]int{}
	mut issues := []string{}
	for value in values.split(',') {
		if value == '' {
			continue
		}
		number := value.int()
		if number < 1 || number > last || number.str() != value {
			issues << '${prefix}-${value} ${unit} inválido'
			continue
		}
		counts[number]++
	}
	for number in 1 .. last + 1 {
		count := counts[number]
		if count == 0 {
			issues << '${prefix}-${number:02} ${unit} ausente'
		} else if count > 1 {
			issues << '${prefix}-${number:02} ${unit} duplicado (${count} registros)'
		}
	}
	return issues
}

fn month_issues(db sqlite.DB) ![]string {
	rows := db.exec('SELECT p.id_harbor_state, p.year, group_concat(m.month) AS months
		FROM data_mare p
		LEFT JOIN month_data m ON m.data_mare_id = p.id
		GROUP BY p.id ORDER BY p.year, p.id_harbor_state')!
	mut issues := []string{}
	for row in rows {
		port := row.get_string('id_harbor_state')
		year := row.get_int('year')
		issues << sequence_issues(row.get_string('months'), 12, '${port} ${year}', 'mês')
	}
	return issues
}

fn day_issues(db sqlite.DB) ![]string {
	rows := db.exec('SELECT p.id_harbor_state, p.year, m.month, group_concat(d.day) AS days
		FROM data_mare p
		JOIN month_data m ON m.data_mare_id = p.id
		LEFT JOIN day_data d ON d.month_data_id = m.id
		GROUP BY m.id ORDER BY p.year, p.id_harbor_state, m.month')!
	mut issues := []string{}
	for row in rows {
		port := row.get_string('id_harbor_state')
		year := row.get_int('year')
		month := row.get_int('month')
		// Meses inválidos já são apontados por month_issues.
		last := time.days_in_month(month, year) or { continue }
		issues << sequence_issues(row.get_string('days'), last, '${port} ${year}-${month:02}', 'dia')
	}
	return issues
}

fn hour_issues(db sqlite.DB) ![]string {
	// Contar por day_data.id impede que cópias do mesmo dia somem seus horários.
	rows := db.exec("WITH daily AS (
			SELECT p.id AS port_id, p.id_harbor_state, p.year, m.month, d.day, count(h.id) AS hours
			FROM data_mare p
			JOIN month_data m ON m.data_mare_id = p.id
			JOIN day_data d ON d.month_data_id = m.id
			LEFT JOIN hour_data h ON h.day_data_id = d.id AND trim(h.hour) <> ''
			GROUP BY d.id
			HAVING count(h.id) < ${minimum_daily_hours}
		)
		SELECT id_harbor_state, year, month, day, group_concat(DISTINCT hours) AS totals
		FROM daily
		GROUP BY port_id, month, day
		ORDER BY year, id_harbor_state, month, day")!
	mut issues := []string{}
	for row in rows {
		port := row.get_string('id_harbor_state')
		year := row.get_int('year')
		month := row.get_int('month')
		day := row.get_int('day')
		totals := row.get_string('totals').replace(',', ' e ')
		issues << '${port} ${year}-${month:02}-${day:02} com ${totals} horários (mínimo de ${minimum_daily_hours})'
	}
	return issues
}
