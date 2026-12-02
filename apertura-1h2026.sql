-- Torneo Apertura 1H2026 PS5 (cerrado). G-E-P desde el primero de cada par.
insert into tournaments (name, players, base, closed, created_at)
select 'Apertura 1H2026 PS5', array['Fer','Lu','Gonza'],
       '{"Fer|Lu":[13,0,6],"Fer|Gonza":[7,1,11],"Lu|Gonza":[8,0,20]}'::jsonb, true, '2026-01-01'
where not exists (select 1 from tournaments where name = 'Apertura 1H2026 PS5');
