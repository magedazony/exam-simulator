-- Migration 037: three tips sections from the owner's own tips file (8 December 2026),
-- with English added and overlaps with earlier sections removed. Added once.

INSERT INTO tip_sections (position, title_en, title_ar, items)
SELECT (SELECT coalesce(max(position), 0) FROM tip_sections) + 1, 'Study smarter', 'ذاكر بذكاء', '[
{
"en": "Set a realistic weekly plan with measurable goals, and leave room for the unexpected.",
"ar": "ضع جدولًا واقعيًا يمكن الالتزام به: حدّد أهدافًا أسبوعية قابلة للقياس، واترك مساحة للالتزامات الطارئة."
},
{
"en": "Book the exam date based on your readiness and practice results, not on optimism alone.",
"ar": "حدّد موعد الاختبار بناءً على مستوى جاهزيتك ونتائج التدريب، لا بالتفاؤل وحده."
},
{
"en": "Learn when a tool is used, what problem it solves and how it affects the decision, instead of memorizing process names or input and output lists.",
"ar": "افهم متى تُستخدم الأداة، وما المشكلة التي تعالجها، وما أثرها على القرار، بدل حفظ أسماء العمليات وقوائم المدخلات والمخرجات منفصلة."
},
{
"en": "Link concepts to each other and to the project stage: what happens before an action, what happens after it, and how a change affects the rest of the plan.",
"ar": "اربط المفاهيم ببعضها وبمراحل المشروع: ما الذي يحدث قبل الإجراء وبعده، وكيف يؤثر التغيير في بقية الخطة."
},
{
"en": "Use practice questions to find gaps after you study a topic. Solving questions does not replace learning.",
"ar": "استخدم الأسئلة التدريبية لتشخيص فجوات المعرفة بعد دراسة الموضوع؛ ولا تجعل حل الأسئلة بديلًا عن التعلم."
},
{
"en": "Keep short notes or review cards for similar terms, formulas and when each one applies, and review them in spaced sessions instead of cramming.",
"ar": "دوّن المصطلحات المتشابهة والصيغ وشروط استخدامها في ملاحظات قصيرة أو بطاقات، وراجعها على جلسات متباعدة بدل حشرها قبل الامتحان."
},
{
"en": "Build up gradually: short timed sessions first, then longer full mock exams.",
"ar": "ابنِ سرعتك وتركيزك تدريجيًا: جلسات قصيرة محددة الوقت أولًا، ثم محاكاة كاملة أطول."
},
{
"en": "Explain concepts to a colleague or discuss them in a study group, and go back to the reference when answers disagree.",
"ar": "اشرح المفاهيم لزميل أو ناقشها في مجموعة دراسة، وارجع إلى المرجع عند تعارض الإجابات."
},
{
"en": "Check numbers such as domain weights, timing and breaks against PMI''s current sources; books written for older editions may be out of date.",
"ar": "راجع الأرقام مثل أوزان المجالات والوقت والاستراحات من مصادر PMI الحالية؛ الكتب التي تشرح إصدارات أقدم قد تكون غير محدثة."
}
]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM tip_sections t WHERE t.title_en = 'Study smarter');

INSERT INTO tip_sections (position, title_en, title_ar, items)
SELECT (SELECT coalesce(max(position), 0) FROM tip_sections) + 1, 'Reading the scenario carefully', 'قراءة السيناريو بدقة', '[
{
"en": "Separate the facts in the question from your own assumptions. Do not add authority, policy or constraints that the question does not mention.",
"ar": "افصل الوقائع المذكورة في السؤال عن افتراضاتك، ولا تضف صلاحية أو سياسة أو قيدًا لم يذكره السؤال."
},
{
"en": "If a scenario starts with one problem and then asks about something else, such as communication or governance, answer the final question, not the topic that caught your eye first.",
"ar": "إذا بدأ السيناريو بمشكلة ثم سأل عن التواصل أو الحوكمة، أجب عن المطلوب النهائي لا الموضوع الذي لفت انتباهك أولًا."
},
{
"en": "Check who is expected to act: the project manager, product owner, sponsor, team or governance body. The right action depends on the role.",
"ar": "تحقق من دور الشخص الذي يُفترض أن يتخذ الإجراء: مدير المشروع أو مالك المنتج أو الراعي أو الفريق أو الجهة الحاكمة؛ فالإجراء الصحيح يعتمد على الدور."
},
{
"en": "Note constraints, success criteria and the authority available. The best option changes if a decision is beyond the project manager''s authority or breaks an acceptance criterion.",
"ar": "لاحظ القيود ومعايير النجاح والسلطة المتاحة؛ قد يتغير الخيار الأفضل إذا تجاوز القرار صلاحية مدير المشروع أو تعارض مع معيار قبول."
},
{
"en": "Tell a stakeholder''s stated request apart from the need behind it, and answer the need.",
"ar": "فرّق بين الطلب المعلن لصاحب المصلحة والسبب أو الحاجة التي تقف وراءه، وعالج الحاجة."
},
{
"en": "Risk, issue or change request? A risk might happen, an issue is happening now, and a proposed change is assessed through the agreed route.",
"ar": "فرّق بين الخطر والمشكلة وطلب التغيير: الخطر احتمال مستقبلي، والمشكلة حدث قائم، والتغيير المقترح يُقيّم عبر المسار المناسب."
},
{
"en": "Meet an unfamiliar term? Read the sentence before and after it, and do not build your answer on one word.",
"ar": "إذا قابلت مصطلحًا غير مألوف، اقرأ الجملة وما قبلها وبعدها، ولا تبنِ الإجابة على كلمة منفردة."
}
]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM tip_sections t WHERE t.title_en = 'Reading the scenario carefully');

INSERT INTO tip_sections (position, title_en, title_ar, items)
SELECT (SELECT coalesce(max(position), 0) FROM tip_sections) + 1, 'Choosing and checking your answer', 'اختيار الإجابة ومراجعتها', '[
{
"en": "When two options look alike, find the deciding difference: timing, authority, value, risk and how collaborative each one is.",
"ar": "عند تشابه خيارين، ابحث عن الفارق الحاسم بينهما: التوقيت والصلاحية والقيمة والمخاطر ودرجة التعاون."
},
{
"en": "Absolute words such as always and never are often wrong, but do not reject them automatically; test them against the facts and exceptions in the scenario.",
"ar": "العبارات المطلقة مثل «دائمًا» و«أبدًا» كثيرًا ما تكون خاطئة، لكن لا ترفضها تلقائيًا؛ اختبرها مقابل الوقائع والاستثناءات في السيناريو."
},
{
"en": "In calculations, decide what is asked first, choose the right formula, then check the units and whether the result points the right way.",
"ar": "في المسائل الحسابية حدّد المطلوب أولًا، ثم اختر المعادلة الصحيحة، وتحقق من الوحدة واتجاه النتيجة."
},
{
"en": "Before moving on, check that the option you select is the one you meant, especially when options are worded alike.",
"ar": "قبل الانتقال، تحقق أن الخيار الذي حددته هو الذي تقصده، خصوصًا عندما تتشابه صياغة الخيارات."
},
{
"en": "Do not change an answer just because you feel anxious. Change it only when you find evidence in the question or a clear error in your reasoning.",
"ar": "لا تغيّر إجابتك لمجرد القلق؛ غيّرها فقط إذا وجدت دليلًا في السؤال أو خطأً واضحًا في منطقك."
},
{
"en": "In hybrid projects, manage each part in the way that suits it: stable, clear parts with a plan, changing parts with short cycles and feedback.",
"ar": "في النهج الهجين، أدر كل جزء بالطريقة المناسبة له: الأجزاء الواضحة والمستقرة بخطة، والأجزاء المتغيرة بدورات قصيرة وتغذية راجعة."
},
{
"en": "Report facts, risks and problems accurately and on time. Hiding bad news is never the right answer.",
"ar": "أبلغ عن الوقائع والمخاطر والمشكلات بدقة وفي الوقت المناسب؛ إخفاء الأخبار السيئة ليس الإجابة الصحيحة أبدًا."
},
{
"en": "Use leftover time on flagged questions: start with the ones you have not decided, and look for a new clue instead of rereading without a goal.",
"ar": "استخدم الوقت المتبقي لمراجعة الأسئلة المعلّمة: ابدأ بما لم تحسمه، وابحث عن قرينة جديدة بدل إعادة القراءة بلا هدف."
},
{
"en": "Prepare logistics early: the test center or your computer and connection, your ID and what is allowed, as stated in your appointment notice. Do not assume the real exam screen works like any simulator, this one included.",
"ar": "جهّز المتطلبات مبكرًا: موقع الاختبار أو جهازك والاتصال والهوية والأدوات المسموحة وفق إشعار موعدك، ولا تفترض أن شاشة الاختبار الحقيقي تعمل مثل أي محاكٍ، ومنه هذا المحاكي."
}
]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM tip_sections t WHERE t.title_en = 'Choosing and checking your answer');

-- The absolute-words rule was too strong; keep it as a warning, not an automatic rule.
UPDATE tip_sections t
SET items = (SELECT jsonb_agg(CASE WHEN i->>'en' LIKE 'Be suspicious of absolute words%'
  THEN jsonb_build_object('en', 'Be suspicious of absolute words: always, never, all, none, only, immediately. Project work depends on context, so they are often wrong, but test them against the scenario instead of rejecting them automatically (safety and ethics are real absolutes).',
                          'ar', 'احذر الكلمات المطلقة: always و never و all و none و only و immediately. إدارة المشاريع تعتمد على السياق، فهذه كثيرًا ما تكون خاطئة، لكن اختبرها مقابل السيناريو بدل رفضها تلقائيًا (السلامة والأخلاقيات قواعد مطلقة فعلًا).')
  ELSE i END ORDER BY n) FROM jsonb_array_elements(t.items) WITH ORDINALITY AS x(i, n))
WHERE t.title_en = 'Eliminating answers';
