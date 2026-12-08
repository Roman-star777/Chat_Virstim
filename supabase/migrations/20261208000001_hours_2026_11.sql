-- Години працівників за листопад 2026 (з таблиці Hodiny_listopad_2026.xlsx).
--
-- Працівника шукаємо за імʼям без урахування регістру, зайвих пробілів і порядку слів
-- («Andriianov Herman» = «Herman Andriianov»). Якщо знайдено — записуємо години за 2026-11
-- (наявні дані інших місяців не змінюються; якщо за листопад уже щось було — замінюється).
-- Якщо працівника було прибрано зі списку — повертаємо його (він працював у листопаді).
-- Кого немає у списку — додаємо як активного працівника з типом договору з таблиці.
-- Якщо збіглося менше половини імен (наприклад, у базі імена кирилицею), міграція зупиняється
-- з помилкою і нічого не змінює, щоб не наробити дублікатів.
-- Зміни записуються в «Історію змін» від імені Романа.

do $$
declare
  roman uuid := (select id from public.members where name = 'Роман' limit 1);
  r record;
  emp uuid;
  matched int := 0;
  total int := 0;
  created text[] := '{}';
begin
  create temp table nov_hours (full_name text, hours numeric, contract_type text) on commit drop;
  insert into nov_hours values
    ('Andriianov Herman',   204,   'DPČ'),
    ('Andriushchenko Nina', 190.5, 'DPČ'),
    ('Dolnykova Marianna',  174,   'DPČ'),
    ('Domeshkina Valerria', 123,   'DPČ'),
    ('Havryliuk Oksana',    190,   'DPČ'),
    ('Paseka Liudmyla',     54,    'DPČ'),
    ('Pushchak Diana',      177,   'DPČ'),
    ('Semybratova Alina',   107.5, 'DPČ'),
    ('Gazda Natalia',       167.5, 'DPČ'),
    ('Gazda Zsuzsanna',     196,   'DPČ');

  -- Ключ імені: слова в нижньому регістрі, відсортовані.
  create temp table emp_keys on commit drop as
    select e.id, (select string_agg(w, ' ' order by w)
                  from regexp_split_to_table(lower(btrim(e.full_name)), '\s+') w) as k, e.active
    from public.employees e;

  for r in select * from nov_hours loop
    total := total + 1;
    select id into emp from emp_keys
      where k = (select string_agg(w, ' ' order by w) from regexp_split_to_table(lower(btrim(r.full_name)), '\s+') w)
      order by active desc limit 1;
    if emp is not null then
      matched := matched + 1;
    end if;
  end loop;

  if (select count(*) from public.employees) > 0 and matched * 2 < total then
    raise exception 'Листопад 2026: збіглося лише % з % імен — перевірте, як записані імена у списку працівників', matched, total;
  end if;

  for r in select * from nov_hours loop
    select id into emp from emp_keys
      where k = (select string_agg(w, ' ' order by w) from regexp_split_to_table(lower(btrim(r.full_name)), '\s+') w)
      order by active desc limit 1;
    if emp is null then
      perform set_config('app.employee_action', 'create', true);
      insert into public.employees (full_name, contract_type, active, updated_by)
        values (r.full_name, r.contract_type, true, roman)
        returning id into emp;
      created := created || r.full_name;
    elsif not (select active from public.employees where id = emp) then
      -- Працював у листопаді, але був прибраний зі списку — повертаємо.
      update public.employees set active = true, updated_by = roman where id = emp;
    end if;
    insert into public.employee_hours (employee_id, month, hours, updated_by)
      values (emp, date '2026-11-01', r.hours, roman)
      on conflict (employee_id, month) do update set hours = excluded.hours, updated_by = excluded.updated_by;
  end loop;

  raise notice 'Листопад 2026: години записано для % працівників, нових додано: % %', total, coalesce(array_length(created, 1), 0), created;
end $$;
