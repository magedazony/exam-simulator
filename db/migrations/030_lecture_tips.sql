-- Migration 030: tips from the owner's lectures 9 and 10 (performance, stakeholders, closing,
-- improvement and change). Added once, after the existing sections; skipped if the title exists.
-- No BEGIN/COMMIT here: scripts/migrate.ts wraps every file in one transaction.

INSERT INTO tip_sections (position, title_en, title_ar, items)
SELECT (SELECT coalesce(max(position), 0) FROM tip_sections) + 1,
       'Performance, closing and change',
       'الأداء والإغلاق وإدارة التغيير',
       '[
 {"en": "Compare EV with PV for schedule performance and EV with AC for cost performance.", "ar": "قارن EV بـ PV لأداء الجدول، وقارن EV بـ AC لأداء التكلفة."},
 {"en": "Meeting the documented requirements does not always mean expectations are met; clarify important expectations early.", "ar": "تحقيق المتطلبات الموثقة لا يعني دائمًا تحقيق التوقعات؛ وضّح التوقعات المهمة مبكرًا."},
 {"en": "Use a burndown chart for remaining work and a cumulative flow diagram to inspect flow and bottlenecks.", "ar": "استخدم الـ burndown chart للعمل المتبقي، والـ cumulative flow diagram لفحص تدفق العمل والاختناقات."},
 {"en": "Raw data becomes useful information for decisions after analysis and comparison with a baseline.", "ar": "البيانات الخام تصبح معلومات مفيدة للقرار بعد تحليلها ومقارنتها بخط الأساس."},
 {"en": "Cancelling a project does not remove closing duties: document, archive, capture lessons and release resources.", "ar": "إلغاء المشروع لا يلغي مهام الإغلاق: وثّق، وأرشف، وسجّل الدروس المستفادة، وحرّر الموارد."},
 {"en": "PDCA: plan the change, try it, check the evidence, then standardize or adjust based on the results.", "ar": "PDCA: خطط للتغيير، جرّبه، افحص الأدلة، ثم اعتمده كمعيار أو عدّله حسب النتائج."},
 {"en": "Find the source of resistance and tailor the response instead of using one generic answer.", "ar": "اعرف مصدر المقاومة وكيّف الاستجابة له بدل حل واحد عام لكل الحالات."},
 {"en": "Assess the impact of an external change before choosing the response: a change request in predictive work or the backlog in agile.", "ar": "قيّم أثر التغيير الخارجي قبل اختيار الاستجابة: طلب تغيير في الـ predictive أو الـ backlog في الـ agile."},
 {"en": "Output is not outcome: delivering is not the same as adoption and realized business benefit.", "ar": "المخرج ليس النتيجة: التسليم ليس هو نفسه التبني وتحقق الفائدة للأعمال."}
]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM tip_sections t WHERE t.title_en = 'Performance, closing and change');
