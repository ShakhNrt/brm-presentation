/**
 * BRM survey builder (v3, four languages: English, 한국어, Русский, O‘zbekcha)
 *
 * Builds ONE Google Form with ONE share link. Respondents pick a language on the first page
 * and are routed to a full copy of the questionnaire in that language. The script also creates:
 *   - "BRM Survey Responses" spreadsheet: raw Google Forms tab (proof of collection, timestamps)
 *   - "data_tidy" tab: one row per response, item codes as columns, all four languages merged
 *     (filled automatically on every submission by an installable trigger)
 *   - "codebook" tab: every item in every language with its code
 *
 * HOW TO RUN (about 1 minute):
 *   1. https://script.google.com -> New project -> paste this whole file -> Ctrl+S
 *   2. Select buildBRMSurvey -> Run -> grant permissions
 *   3. Copy "SURVEY LINK" from the Execution log
 * If a submission is ever missing from data_tidy, run rebuildTidySheet() once.
 *
 * SINGLE SOURCE OF TRUTH: the SURVEY object below. survey/render_questionnaire.js turns it into
 * survey/questionnaire.md, so never edit questionnaire.md by hand.
 */

var LANGS = ['en', 'ko', 'ru', 'uz'];

var SURVEY = {
  title: 'AI & Studying Survey / 생성형 AI와 학습 / ИИ и учёба / Sun’iy intellekt va o‘qish',
  intro: '3-minute anonymous student survey · 3분 익명 대학생 설문 · Анонимный опрос студентов, 3 минуты · ' +
         'Talabalar uchun 3 daqiqalik anonim so‘rovnoma',

  language: {
    code: 'LANG',
    title: 'Choose your language / 언어를 선택하세요 / Выберите язык / Tilni tanlang',
    options: [
      { value: 'en', label: 'English' },
      { value: 'ko', label: '한국어' },
      { value: 'ru', label: 'Русский' },
      { value: 'uz', label: 'O‘zbekcha' }
    ]
  },

  scales: {
    freq: {
      en: '1 = Never · 2 = Rarely · 3 = Sometimes · 4 = Often · 5 = Very often',
      ko: '1 = 전혀 없음 · 2 = 거의 없음 · 3 = 가끔 · 4 = 자주 · 5 = 매우 자주',
      ru: '1 = Никогда · 2 = Редко · 3 = Иногда · 4 = Часто · 5 = Очень часто',
      uz: '1 = Hech qachon · 2 = Kamdan-kam · 3 = Ba’zan · 4 = Tez-tez · 5 = Juda tez-tez'
    },
    agree: {
      en: '1 = Strongly disagree · 2 = Disagree · 3 = Neutral · 4 = Agree · 5 = Strongly agree',
      ko: '1 = 전혀 그렇지 않다 · 2 = 그렇지 않다 · 3 = 보통이다 · 4 = 그렇다 · 5 = 매우 그렇다',
      ru: '1 = Совершенно не согласен(на) · 2 = Не согласен(на) · 3 = Нейтрально · 4 = Согласен(на) · 5 = Полностью согласен(на)',
      uz: '1 = Mutlaqo qo‘shilmayman · 2 = Qo‘shilmayman · 3 = Betaraf · 4 = Qo‘shilaman · 5 = To‘liq qo‘shilaman'
    }
  },

  // Pages in the order a respondent sees them. Each page holds questions:
  //   choice: single choice; options with `stop: true` end the survey (screening)
  //   grid:   1-5 Likert grid; each row is one item with its own code
  pages: [
    {
      id: 'consent',
      title: { en: 'Consent', ko: '연구 참여 동의', ru: 'Согласие на участие', uz: 'Ishtirok etishga rozilik' },
      text: {
        en: 'This survey is part of a Business Research Methods course project at Keimyung University (Daegu, Korea) ' +
            'on how university students\' use of generative AI relates to their learning. It takes about 3 minutes. ' +
            'Participation is voluntary and anonymous: no names, e-mails or contact details are collected, and you may ' +
            'stop at any time. Answers are used only for this study and reported only in aggregate.',
        ko: '본 설문은 계명대학교(대구) \'경영조사방법론\' 수업 연구 프로젝트로, 대학생의 생성형 AI 사용이 학습과 어떤 관련이 ' +
            '있는지 조사합니다. 약 3분이 소요됩니다. 참여는 자발적이며 익명으로 진행됩니다. 이름, 이메일, 연락처는 수집하지 않으며 ' +
            '언제든지 중단할 수 있습니다. 응답은 본 연구에만 사용되며 통계 형태로만 보고됩니다.',
        ru: 'Этот опрос проводится в рамках учебного проекта по курсу «Методы бизнес-исследований» в Университете Кемён ' +
            '(Тэгу, Корея) и посвящён тому, как использование генеративного ИИ связано с учёбой студентов. Он займёт около ' +
            '3 минут. Участие добровольное и анонимное: имена, e-mail и контактные данные не собираются, и вы можете ' +
            'прекратить участие в любой момент. Ответы используются только для этого исследования и только в обобщённом виде.',
        uz: 'Ushbu so‘rovnoma Keimyung universiteti (Tegu, Koreya) «Biznes tadqiqot usullari» fani bo‘yicha o‘quv ' +
            'loyihasining bir qismi bo‘lib, talabalarning generativ sun’iy intellektdan foydalanishi ularning o‘qishi bilan ' +
            'qanday bog‘liqligini o‘rganadi. U taxminan 3 daqiqa vaqt oladi. Ishtirok ixtiyoriy va anonim: ism, e-pochta ' +
            'yoki aloqa ma’lumotlari to‘planmaydi, istalgan vaqtda to‘xtatishingiz mumkin. Javoblar faqat ushbu tadqiqot ' +
            'uchun ishlatiladi va faqat umumlashtirilgan holda e’lon qilinadi.'
      },
      questions: [
        { type: 'choice', code: 'CONSENT',
          title: { en: 'I have read the information above and agree to participate.',
                   ko: '위 내용을 읽었으며 설문 참여에 동의합니다.',
                   ru: 'Я ознакомился(-ась) с информацией выше и согласен(-на) участвовать.',
                   uz: 'Yuqoridagi ma’lumot bilan tanishdim va ishtirok etishga roziman.' },
          options: [
            { value: 'yes', en: 'Yes', ko: '예', ru: 'Да', uz: 'Ha' },
            { value: 'no', stop: true, en: 'No', ko: '아니요', ru: 'Нет', uz: 'Yo‘q' }
          ] }
      ]
    },
    {
      id: 'screen_student',
      title: { en: 'About your studies', ko: '대상 확인 (1/2)', ru: 'Ваша учёба', uz: 'O‘qishingiz haqida' },
      questions: [
        { type: 'choice', code: 'STUDENT',
          title: { en: 'Are you currently a university student?',
                   ko: '현재 대학(원)에 재학 중입니까?',
                   ru: 'Вы сейчас учитесь в университете?',
                   uz: 'Hozir universitetda o‘qiysizmi?' },
          options: [
            { value: 'bachelor', en: 'Yes, bachelor’s degree', ko: '예, 학부생', ru: 'Да, бакалавриат', uz: 'Ha, bakalavriat' },
            { value: 'graduate', en: 'Yes, master’s or PhD', ko: '예, 대학원생 (석사/박사)', ru: 'Да, магистратура или аспирантура', uz: 'Ha, magistratura yoki doktorantura' },
            { value: 'not_enrolled', en: 'No, but I am studying (applicant, gap year, courses, self-study) and I am 18 or older', ko: '아니요, 하지만 공부 중입니다 (입시 준비, 휴학, 학원·강좌, 독학), 만 18세 이상', ru: 'Нет, но я учусь (абитуриент, академ, курсы, самообучение), мне 18 или больше', uz: 'Yo‘q, lekin o‘qiyapman (abituriyent, akademik ta’til, kurslar, mustaqil o‘qish), yoshim 18 yoki undan katta' },
            { value: 'no', stop: true, en: 'No, I am not studying at the moment', ko: '아니요, 현재 공부하고 있지 않습니다', ru: 'Нет, сейчас я не учусь', uz: 'Yo‘q, hozir o‘qimayapman' }
          ] }
      ]
    },
    {
      id: 'screen_ai',
      title: { en: 'About your studies', ko: '대상 확인 (2/2)', ru: 'Ваша учёба', uz: 'O‘qishingiz haqida' },
      questions: [
        { type: 'choice', code: 'SCREEN',
          title: { en: 'In the past month, have you used a generative AI tool (ChatGPT, Claude, Gemini, etc.) for your studies?',
                   ko: '지난 한 달 동안 학업에 생성형 AI 도구(ChatGPT, Claude, Gemini 등)를 사용한 적이 있습니까?',
                   ru: 'Пользовались ли вы за последний месяц инструментами генеративного ИИ (ChatGPT, Claude, Gemini и др.) для учёбы?',
                   uz: 'So‘nggi bir oy ichida o‘qishingiz uchun generativ sun’iy intellekt vositalaridan (ChatGPT, Claude, Gemini va boshqalar) foydalandingizmi?' },
          options: [
            { value: 'yes', en: 'Yes', ko: '예', ru: 'Да', uz: 'Ha' },
            { value: 'no', stop: true, en: 'No', ko: '아니요', ru: 'Нет', uz: 'Yo‘q' }
          ] }
      ]
    },
    {
      id: 'ai_use',
      construct: 'GenAI use (IV)',
      title: { en: 'Your AI use', ko: '생성형 AI 사용', ru: 'Как вы используете ИИ', uz: 'Sun’iy intellektdan foydalanishingiz' },
      questions: [
        { type: 'choice', code: 'AI_FREQ',
          title: { en: 'How often do you use AI for studying?',
                   ko: '학업에 AI를 얼마나 자주 사용합니까?',
                   ru: 'Как часто вы используете ИИ для учёбы?',
                   uz: 'O‘qish uchun sun’iy intellektdan qanchalik tez-tez foydalanasiz?' },
          options: [
            { value: 'daily', en: 'Daily', ko: '매일', ru: 'Каждый день', uz: 'Har kuni' },
            { value: 'several_week', en: 'Several times a week', ko: '주 여러 번', ru: 'Несколько раз в неделю', uz: 'Haftasiga bir necha marta' },
            { value: 'weekly', en: 'About once a week', ko: '주 1회 정도', ru: 'Примерно раз в неделю', uz: 'Haftasiga taxminan bir marta' },
            { value: 'less_weekly', en: 'Less than once a week', ko: '주 1회 미만', ru: 'Реже раза в неделю', uz: 'Haftasiga bir martadan kam' }
          ] },
        { type: 'grid', scale: 'freq',
          title: { en: 'How often do you do the following when studying?',
                   ko: '학업을 할 때 다음을 얼마나 자주 하십니까?',
                   ru: 'Как часто во время учёбы вы делаете следующее?',
                   uz: 'O‘qish jarayonida quyidagilarni qanchalik tez-tez qilasiz?' },
          rows: [
            { code: 'GAU1', en: 'Use AI to understand course concepts or answer course questions',
              ko: '수업 내용의 개념을 이해하거나 질문에 답하기 위해 AI를 사용한다',
              ru: 'Использую ИИ, чтобы понять учебный материал или ответить на вопросы по курсу',
              uz: 'Fan mavzularini tushunish yoki fan bo‘yicha savollarga javob topish uchun sun’iy intellektdan foydalanaman' },
            { code: 'GAU2', en: 'Use AI to help complete assignments, quizzes or exercises',
              ko: '과제, 퀴즈 또는 연습문제를 완성하는 데 AI의 도움을 받는다',
              ru: 'Использую ИИ при выполнении заданий, тестов или упражнений',
              uz: 'Topshiriqlar, testlar yoki mashqlarni bajarishda sun’iy intellekt yordamidan foydalanaman' },
            { code: 'GAU5', en: 'Use AI for writing tasks (drafting, editing, summarising)',
              ko: '글쓰기 작업(초안 작성, 수정, 요약)에 AI를 사용한다',
              ru: 'Использую ИИ для письменных работ (черновики, редактирование, краткое изложение)',
              uz: 'Yozma ishlar uchun (qoralama yozish, tahrirlash, qisqacha bayon qilish) sun’iy intellektdan foydalanaman' }
          ] }
      ]
    },
    {
      id: 'ai_effects',
      construct: 'Cognitive relief (M1), cognitive offloading (M3)',
      title: { en: 'How AI affects your studying', ko: 'AI가 학습에 미치는 영향', ru: 'Как ИИ влияет на вашу учёбу', uz: 'Sun’iy intellekt o‘qishingizga qanday ta’sir qiladi' },
      questions: [
        { type: 'grid', scale: 'agree',
          title: { en: 'How does AI help you? How much do you agree?',
                   ko: 'AI는 학습에 어떤 도움이 됩니까? 얼마나 동의하십니까?',
                   ru: 'Чем вам помогает ИИ? Насколько вы согласны?',
                   uz: 'Sun’iy intellekt sizga qanday yordam beradi? Qanchalik qo‘shilasiz?' },
          rows: [
            { code: 'CR1', en: 'Using AI for my studies helps clarify difficult concepts, making learning easier',
              ko: '학업에 AI를 사용하면 어려운 개념이 명확해져 학습이 쉬워진다',
              ru: 'Использование ИИ в учёбе помогает прояснить сложные понятия, и учиться становится легче',
              uz: 'O‘qishda sun’iy intellektdan foydalanish murakkab tushunchalarni oydinlashtiradi va o‘rganishni osonlashtiradi' },
            { code: 'CR2', en: 'Using AI for my studies helps me complete tasks, reducing academic pressure',
              ko: '학업에 AI를 사용하면 과제 완성에 도움이 되어 학업 부담이 줄어든다',
              ru: 'Использование ИИ в учёбе помогает мне выполнять задания и снижает учебную нагрузку',
              uz: 'O‘qishda sun’iy intellektdan foydalanish topshiriqlarni bajarishga yordam beradi va o‘quv yukini kamaytiradi' },
            { code: 'CR3', en: 'Using AI for my studies helps me solve challenging problems, making learning more efficient',
              ko: '학업에 AI를 사용하면 어려운 문제 해결에 도움이 되어 학습이 더 효율적이다',
              ru: 'Использование ИИ в учёбе помогает мне решать трудные задачи, и учёба становится эффективнее',
              uz: 'O‘qishda sun’iy intellektdan foydalanish qiyin masalalarni yechishga yordam beradi va o‘qishni samaraliroq qiladi' }
          ] },
        { type: 'grid', scale: 'agree',
          title: { en: 'How does AI affect your own thinking? How much do you agree?',
                   ko: 'AI는 스스로 생각하는 데 어떤 영향을 줍니까? 얼마나 동의하십니까?',
                   ru: 'Как ИИ влияет на ваше собственное мышление? Насколько вы согласны?',
                   uz: 'Sun’iy intellekt o‘z fikrlashingizga qanday ta’sir qiladi? Qanchalik qo‘shilasiz?' },
          rows: [
            { code: 'CO2', en: 'Using AI for my studies results in my acquiring only superficial knowledge',
              ko: '학업에 AI를 사용하면 피상적인 지식만 얻게 된다',
              ru: 'Из-за использования ИИ в учёбе я получаю лишь поверхностные знания',
              uz: 'O‘qishda sun’iy intellektdan foydalanish tufayli faqat yuzaki bilim olaman' },
            { code: 'CO3', en: 'Using AI for my studies leads me to consistently rely on AI-generated solutions',
              ko: '학업에 AI를 사용하면 AI가 만든 답에 계속 의존하게 된다',
              ru: 'Из-за использования ИИ в учёбе я постоянно полагаюсь на готовые решения ИИ',
              uz: 'O‘qishda sun’iy intellektdan foydalanish meni doimo sun’iy intellekt bergan tayyor yechimlarga tayanadigan qilib qo‘yadi' },
            { code: 'CO4', en: 'Using AI for my studies reduces my willingness to think and explore independently',
              ko: '학업에 AI를 사용하면 스스로 생각하고 탐구하려는 의지가 줄어든다',
              ru: 'Использование ИИ в учёбе снижает моё желание думать и разбираться самостоятельно',
              uz: 'O‘qishda sun’iy intellektdan foydalanish mustaqil fikrlash va izlanishga bo‘lgan istagimni kamaytiradi' }
          ] }
      ]
    },
    {
      id: 'ai_answers',
      construct: 'Information overload (M2) + attention check',
      title: { en: 'Working with AI answers', ko: 'AI 답변 활용', ru: 'Работа с ответами ИИ', uz: 'Sun’iy intellekt javoblari bilan ishlash' },
      questions: [
        { type: 'grid', scale: 'agree',
          title: { en: 'How much do you agree?', ko: '얼마나 동의하십니까?', ru: 'Насколько вы согласны?', uz: 'Qanchalik qo‘shilasiz?' },
          rows: [
            { code: 'IO1', en: 'AI tools give me more information than I can efficiently use',
              ko: 'AI 도구는 내가 효율적으로 활용할 수 있는 것보다 더 많은 정보를 제공한다',
              ru: 'Инструменты ИИ дают мне больше информации, чем я могу эффективно использовать',
              uz: 'Sun’iy intellekt vositalari men samarali foydalana oladiganimdan ko‘proq ma’lumot beradi' },
            { code: 'IO2', en: 'I spend a lot of time checking whether AI answers are accurate',
              ko: 'AI 답변이 정확한지 확인하는 데 많은 시간을 쓴다',
              ru: 'Я трачу много времени на проверку точности ответов ИИ',
              uz: 'Sun’iy intellekt javoblarining to‘g‘riligini tekshirishga ko‘p vaqt sarflayman' },
            { code: 'ATT', en: 'To show you are reading carefully, please select 4',
              ko: '주의 깊게 읽고 있다면 4를 선택해 주세요',
              ru: 'Чтобы показать, что вы читаете внимательно, выберите 4',
              uz: 'Diqqat bilan o‘qiyotganingizni ko‘rsatish uchun 4 ni tanlang' },
            { code: 'IO4', en: 'Separating useful from unreliable information in AI answers distracts me from my studies',
              ko: 'AI 답변에서 유용한 정보와 신뢰할 수 없는 정보를 가려내느라 학업에 집중하기 어렵다',
              ru: 'Необходимость отделять полезную информацию от недостоверной в ответах ИИ отвлекает меня от учёбы',
              uz: 'Sun’iy intellekt javoblarida foydali ma’lumotni ishonchsizidan ajratish meni o‘qishdan chalg‘itadi' }
          ] }
      ]
    },
    {
      id: 'outcomes',
      construct: 'Academic productivity (DV1), critical thinking (DV2)',
      title: { en: 'You as a student', ko: '나의 학습', ru: 'Вы как студент', uz: 'Siz talaba sifatida' },
      text: {
        en: 'Now think about your studying in general, not only when you use AI.',
        ko: '이제 AI를 사용할 때만이 아니라 평소의 학습 전반을 생각해 주십시오.',
        ru: 'Теперь подумайте о своей учёбе в целом, а не только о работе с ИИ.',
        uz: 'Endi faqat sun’iy intellektdan foydalanganingizda emas, umuman o‘qishingiz haqida o‘ylang.'
      },
      questions: [
        { type: 'grid', scale: 'agree',
          title: { en: 'Over the past month, how much do you agree?',
                   ko: '지난 한 달 동안을 생각할 때 얼마나 동의하십니까?',
                   ru: 'Насколько вы согласны, если говорить о последнем месяце?',
                   uz: 'So‘nggi bir oyni o‘ylab, qanchalik qo‘shilasiz?' },
          rows: [
            { code: 'AP2', en: 'I complete my coursework efficiently',
              ko: '과제와 학업을 효율적으로 완수한다',
              ru: 'Я эффективно выполняю учебные задания',
              uz: 'O‘quv topshiriqlarimni samarali bajaraman' },
            { code: 'AP3', en: 'I stay focused when I study',
              ko: '공부할 때 집중력을 유지한다',
              ru: 'Во время учёбы я сохраняю концентрацию',
              uz: 'O‘qiyotganimda diqqatimni jamlay olaman' },
            { code: 'AP4', en: 'I understand and remember what I study',
              ko: '공부한 내용을 이해하고 기억한다',
              ru: 'Я понимаю и запоминаю то, что изучаю',
              uz: 'O‘rganayotgan narsalarimni tushunaman va eslab qolaman' }
          ] },
        { type: 'grid', scale: 'agree',
          title: { en: 'In general, how much do you agree?',
                   ko: '평소의 나를 생각할 때 얼마나 동의하십니까?',
                   ru: 'Насколько вы согласны в целом?',
                   uz: 'Umuman olganda, qanchalik qo‘shilasiz?' },
          rows: [
            { code: 'CT1', en: 'I evaluate the evidence before accepting a claim',
              ko: '주장을 받아들이기 전에 근거를 평가한다',
              ru: 'Прежде чем принять какое-либо утверждение, я оцениваю доказательства',
              uz: 'Biror fikrni qabul qilishdan oldin uning dalillarini baholayman' },
            { code: 'CT2', en: 'I question information, even when it comes from a source I trust',
              ko: '신뢰하는 출처의 정보라도 의문을 가진다',
              ru: 'Я подвергаю информацию сомнению, даже если она из источника, которому я доверяю',
              uz: 'Hatto ishonadigan manbamdan kelgan ma’lumotni ham shubha ostiga olaman' },
            { code: 'CT3', en: 'I can analyse a problem on my own without outside help',
              ko: '외부 도움 없이 스스로 문제를 분석할 수 있다',
              ru: 'Я могу самостоятельно проанализировать проблему без посторонней помощи',
              uz: 'Muammoni tashqi yordamsiz mustaqil tahlil qila olaman' }
          ] }
      ]
    },
    {
      id: 'about_you',
      construct: 'Demographics / RQ4 groups',
      title: { en: 'About you', ko: '기본 정보', ru: 'О вас', uz: 'Siz haqingizda' },
      questions: [
        { type: 'choice', code: 'GENDER',
          title: { en: 'Gender', ko: '성별', ru: 'Пол', uz: 'Jinsingiz' },
          options: [
            { value: 'male', en: 'Male', ko: '남', ru: 'Мужской', uz: 'Erkak' },
            { value: 'female', en: 'Female', ko: '여', ru: 'Женский', uz: 'Ayol' },
            { value: 'na', en: 'Prefer not to say', ko: '응답 안 함', ru: 'Предпочитаю не указывать', uz: 'Aytishni xohlamayman' }
          ] },
        { type: 'choice', code: 'YEAR',
          title: { en: 'Year of study in your current programme', ko: '현재 과정의 학년', ru: 'Курс обучения в текущей программе', uz: 'Hozirgi dasturdagi o‘qish kursingiz' },
          options: [
            { value: '1', en: '1', ko: '1', ru: '1', uz: '1' },
            { value: '2', en: '2', ko: '2', ru: '2', uz: '2' },
            { value: '3', en: '3', ko: '3', ru: '3', uz: '3' },
            { value: '4', en: '4', ko: '4', ru: '4', uz: '4' },
            { value: '5+', en: '5+', ko: '5+', ru: '5+', uz: '5+' }
          ] },
        { type: 'choice', code: 'MAJOR',
          title: { en: 'Field of study', ko: '전공 계열', ru: 'Направление обучения', uz: 'Ta’lim yo‘nalishi' },
          options: [
            { value: 'business_econ', en: 'Business & Economics', ko: '경영·경제', ru: 'Бизнес и экономика', uz: 'Biznes va iqtisodiyot' },
            { value: 'humanities_social', en: 'Humanities & Social Sciences', ko: '인문·사회', ru: 'Гуманитарные и социальные науки', uz: 'Gumanitar va ijtimoiy fanlar' },
            { value: 'science_eng', en: 'Science & Engineering', ko: '자연·공학', ru: 'Естественные и технические науки', uz: 'Tabiiy va texnik fanlar' },
            { value: 'arts_sports_health', en: 'Arts, Sports & Health', ko: '예체능·보건', ru: 'Искусство, спорт и здравоохранение', uz: 'San’at, sport va sog‘liqni saqlash' },
            { value: 'other', en: 'Other', ko: '기타', ru: 'Другое', uz: 'Boshqa' }
          ] },
        { type: 'choice', code: 'NATION',
          title: { en: 'Are you studying in your home country or abroad?',
                   ko: '본국에서 공부하고 있습니까, 해외에서 유학 중입니까?',
                   ru: 'Вы учитесь в своей стране или за рубежом?',
                   uz: 'O‘z mamlakatingizda o‘qiysizmi yoki chet elda?' },
          options: [
            { value: 'domestic', en: 'Home country (domestic student)', ko: '본국 (내국인 학생)', ru: 'В своей стране', uz: 'O‘z mamlakatimda' },
            { value: 'international', en: 'Abroad (international student)', ko: '해외 (외국인 유학생)', ru: 'За рубежом (иностранный студент)', uz: 'Chet elda (xorijiy talaba)' }
          ] },
        { type: 'choice', code: 'UNIV',
          title: { en: 'Your university', ko: '소속 대학', ru: 'Ваш университет', uz: 'Universitetingiz' },
          options: [
            { value: 'keimyung', en: 'Keimyung University', ko: '계명대학교', ru: 'Университет Кемён (Keimyung)', uz: 'Keimyung universiteti' },
            { value: 'korea_other', en: 'Another university in Korea', ko: '국내 타 대학', ru: 'Другой университет в Корее', uz: 'Koreyadagi boshqa universitet' },
            { value: 'outside_korea', en: 'A university outside Korea', ko: '해외 대학', ru: 'Университет за пределами Кореи', uz: 'Koreyadan tashqaridagi universitet' }
          ] }
      ]
    }
  ],

  confirmation: {
    en: 'Thank you for taking part! It would help a lot if you shared this survey with other university students: ',
    ko: '참여해 주셔서 감사합니다! 다른 대학생 친구들에게도 이 설문을 공유해 주시면 큰 도움이 됩니다: ',
    ru: 'Спасибо за участие! Вы очень поможете, если поделитесь этим опросом с другими студентами: ',
    uz: 'Ishtirokingiz uchun rahmat! Ushbu so‘rovnomani boshqa talabalar bilan ulashsangiz, katta yordam bo‘ladi: '
  }
};

/** Fixed column order of the tidy data tab (and of data/raw exports used by the R pipeline). */
function tidyColumns_() {
  var cols = ['TIMESTAMP', 'RESPONSE_ID', SURVEY.language.code];
  SURVEY.pages.forEach(function (page) {
    page.questions.forEach(function (q) {
      if (q.type === 'choice') cols.push(q.code);
      else q.rows.forEach(function (r) { cols.push(r.code); });
    });
  });
  return cols;
}

function buildBRMSurvey() {
  var COLS_1_5 = ['1', '2', '3', '4', '5'];
  var map = {};   // itemId -> how to decode its answer (stored for the submit trigger)

  // Preferred: run this script from inside a blank form (form > three dots > Apps Script),
  // so it fills that form. Fallback: create a new form (can fail on some accounts with
  // "Failed to create new form").
  var form = null;
  try { form = FormApp.getActiveForm(); } catch (e) {}
  if (form) {
    form.getItems().forEach(function (it) { form.deleteItem(it); });   // safe to re-run
  } else {
    for (var attempt = 1; attempt <= 3 && !form; attempt++) {
      try { form = FormApp.create('BRM Survey'); }
      catch (err) {
        if (attempt === 3) throw new Error('Google refused to create a form. Open forms.google.com, ' +
          'create a blank form, open three dots > Apps Script, paste this code there and run buildBRMSurvey again.');
        Utilities.sleep(5000 * attempt);
      }
    }
  }
  form.setTitle(SURVEY.title);
  form.setDescription(SURVEY.intro);
  try { form.setRequireLogin(false); } catch (e) {}
  form.setProgressBar(false);   // 4 language copies = 33 pages; a bar would show "page 3 of 33"
  form.setCollectEmail(false);
  form.setAllowResponseEdits(false);
  form.setShowLinkToRespondAgain(false);

  // Section 0: language choice (navigation is attached after the language blocks exist)
  var langItem = form.addMultipleChoiceItem().setTitle(SURVEY.language.title).setRequired(true);
  map[langItem.getId()] = { kind: 'lang' };

  var firstPageOf = {};
  LANGS.forEach(function (lang) {
    SURVEY.pages.forEach(function (page, p) {
      var brk = form.addPageBreakItem().setTitle(page.title[lang]);
      if (page.text) brk.setHelpText(page.text[lang]);
      if (p === 0) firstPageOf[lang] = brk;

      page.questions.forEach(function (q) {
        if (q.type === 'choice') {
          var item = form.addMultipleChoiceItem().setTitle(q.title[lang]).setRequired(true);
          var hasStop = q.options.some(function (o) { return o.stop; });
          item.setChoices(q.options.map(function (o) {
            if (!hasStop) return item.createChoice(o[lang]);
            return item.createChoice(o[lang], o.stop ? FormApp.PageNavigationType.SUBMIT
                                                     : FormApp.PageNavigationType.CONTINUE);
          }));
          map[item.getId()] = { kind: 'choice', code: q.code, labels: q.options.map(function (o) { return o[lang]; }),
                                values: q.options.map(function (o) { return o.value; }) };
        } else {
          var grid = form.addGridItem().setTitle(q.title[lang]).setHelpText(SURVEY.scales[q.scale][lang])
            .setColumns(COLS_1_5).setRows(q.rows.map(function (r) { return r[lang]; })).setRequired(true);
          map[grid.getId()] = { kind: 'grid', codes: q.rows.map(function (r) { return r.code; }) };
        }
      });
    });
  });
  // A page break's setGoToPage applies to the page BEFORE it (reached by moving forward).
  // So each language block ends at the NEXT language's first break, not at its own last one.
  for (var li = 1; li < LANGS.length; li++) {
    firstPageOf[LANGS[li]].setGoToPage(FormApp.PageNavigationType.SUBMIT);
  }

  langItem.setChoices(SURVEY.language.options.map(function (o) {
    return langItem.createChoice(o.label, firstPageOf[o.value]);
  }));
  map[langItem.getId()].labels = SURVEY.language.options.map(function (o) { return o.label; });
  map[langItem.getId()].values = SURVEY.language.options.map(function (o) { return o.value; });

  // Responses spreadsheet: raw tab (Google), data_tidy tab (trigger), codebook tab
  var ss = SpreadsheetApp.create('BRM Survey Responses');
  form.setDestination(FormApp.DestinationType.SPREADSHEET, ss.getId());
  var tidy = ss.insertSheet('data_tidy');
  tidy.appendRow(tidyColumns_());
  tidy.setFrozenRows(1);
  writeCodebook_(ss.insertSheet('codebook'));

  try { form.setPublished(true); } catch (e) {}
  var url = form.getPublishedUrl();
  try { url = form.shortenFormUrl(url); } catch (e) {}
  form.setConfirmationMessage(LANGS.map(function (l) { return SURVEY.confirmation[l] + url; }).join('\n\n'));

  // Store the decoding map and register the submit trigger (replacing triggers from older builds)
  var props = PropertiesService.getScriptProperties();
  props.deleteAllProperties();
  var stored = { FORM_ID: form.getId(), SHEET_ID: ss.getId() };
  Object.keys(map).forEach(function (id) { stored['item_' + id] = JSON.stringify(map[id]); });
  props.setProperties(stored);
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'onSurveySubmit') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('onSurveySubmit').forForm(form).onFormSubmit().create();

  Logger.log('====================================================');
  Logger.log('SURVEY LINK (share this): ' + url);
  Logger.log('Survey editor:            ' + form.getEditUrl());
  Logger.log('Responses sheet:          ' + ss.getUrl());
  Logger.log('====================================================');
}

/** Converts one Google Forms response into a row in the fixed tidy column order. */
function tidyRow_(response, props) {
  var cols = tidyColumns_();
  var row = {};
  row.TIMESTAMP = response.getTimestamp();
  row.RESPONSE_ID = response.getId();
  response.getItemResponses().forEach(function (ir) {
    var raw = props.getProperty('item_' + ir.getItem().getId());
    if (!raw) return;
    var m = JSON.parse(raw);
    var ans = ir.getResponse();
    if (m.kind === 'grid') {
      m.codes.forEach(function (code, i) { row[code] = ans[i] ? Number(ans[i]) : ''; });
    } else {
      var idx = m.labels.indexOf(ans);
      row[m.kind === 'lang' ? SURVEY.language.code : m.code] = idx >= 0 ? m.values[idx] : ans;
    }
  });
  return cols.map(function (c) { return row[c] === undefined ? '' : row[c]; });
}

/** Installable trigger: appends each new submission to data_tidy. */
function onSurveySubmit(e) {
  var props = PropertiesService.getScriptProperties();
  var sheet = SpreadsheetApp.openById(props.getProperty('SHEET_ID')).getSheetByName('data_tidy');
  sheet.appendRow(tidyRow_(e.response, props));
}

/**
 * One-off repair for the form built on 2026-11-28 (keeps the link, responses and sheet).
 * Bug: the demographics page was skipped. Run this once from the form's Apps Script editor.
 */
function fixNavigation() {
  var form = FormApp.getActiveForm();
  var breaks = form.getItems(FormApp.ItemType.PAGE_BREAK).map(function (i) { return i.asPageBreakItem(); });
  var per = SURVEY.pages.length;   // 8 pages per language
  if (breaks.length !== per * LANGS.length) throw new Error('Expected ' + per * LANGS.length + ' sections, found ' + breaks.length);
  for (var li = 0; li < LANGS.length; li++) {
    breaks[li * per + per - 1].setGoToPage(FormApp.PageNavigationType.CONTINUE);       // show "About you"
    if (li > 0) breaks[li * per].setGoToPage(FormApp.PageNavigationType.SUBMIT);       // end previous language
  }
  Logger.log('Navigation fixed: each language now shows all ' + per + ' pages, then submits.');
}

/**
 * One-off update for the live form (2026-11-28): adds the "not enrolled but studying, 18+" option
 * to STUDENT in all four languages and relabels "No". Keeps the link, responses and sheet. Run once.
 */
function addApplicantOption() {
  var LIVE_FORM_ID = 'YOUR_FORM_ID';   // form built 2026-11-28
  var form = FormApp.getActiveForm();
  var props = PropertiesService.getScriptProperties();
  if (!form) {
    form = FormApp.openById(props.getProperty('FORM_ID') || LIVE_FORM_ID);
    Logger.log('WARNING: this script is not the one inside the form. The form is updated, but new answers ' +
      'to this question may appear as text in data_tidy. Next time open Apps Script from the form (three dots).');
  }
  var q = SURVEY.pages.filter(function (p) { return p.id === 'screen_student'; })[0].questions[0];
  var done = 0;
  // Find the four STUDENT questions by their title (does not depend on stored properties).
  form.getItems(FormApp.ItemType.MULTIPLE_CHOICE).forEach(function (it) {
    var lang = LANGS.filter(function (l) { return it.getTitle().trim() === q.title[l]; })[0];
    if (!lang) return;
    var item = it.asMultipleChoiceItem();
    item.setChoices(q.options.map(function (o) {
      return item.createChoice(o[lang], o.stop ? FormApp.PageNavigationType.SUBMIT
                                                : FormApp.PageNavigationType.CONTINUE);
    }));
    props.setProperty('item_' + it.getId(), JSON.stringify({ kind: 'choice', code: 'STUDENT',
      labels: q.options.map(function (o) { return o[lang]; }), values: q.options.map(function (o) { return o.value; }) }));
    Logger.log('Updated: ' + lang);
    done++;
  });
  Logger.log('Not-enrolled option added to ' + done + ' of 4 language versions.');
}

/** Rebuilds data_tidy from every stored response (use if the trigger ever missed one). */
function rebuildTidySheet() {
  var props = PropertiesService.getScriptProperties();
  var form = FormApp.openById(props.getProperty('FORM_ID'));
  var sheet = SpreadsheetApp.openById(props.getProperty('SHEET_ID')).getSheetByName('data_tidy');
  var rows = [tidyColumns_()].concat(form.getResponses().map(function (r) { return tidyRow_(r, props); }));
  sheet.clearContents();
  sheet.getRange(1, 1, rows.length, rows[0].length).setValues(rows);
}

function writeCodebook_(sheet) {
  var rows = [['page', 'code', 'type', 'scale', 'en', 'ko', 'ru', 'uz', 'values']];
  SURVEY.pages.forEach(function (page) {
    page.questions.forEach(function (q) {
      if (q.type === 'choice') {
        rows.push([page.id, q.code, 'choice', '', q.title.en, q.title.ko, q.title.ru, q.title.uz,
                   q.options.map(function (o) { return o.value; }).join(' | ')]);
      } else {
        q.rows.forEach(function (r) {
          rows.push([page.id, r.code, 'likert', q.scale, r.en, r.ko, r.ru, r.uz, '1-5']);
        });
      }
    });
  });
  sheet.getRange(1, 1, rows.length, rows[0].length).setValues(rows);
  sheet.setFrozenRows(1);
}

// Lets survey/render_questionnaire.js (Node) read SURVEY; ignored by Apps Script.
if (typeof module !== 'undefined') module.exports = { SURVEY: SURVEY, LANGS: LANGS, tidyColumns_: tidyColumns_ };
