import 'package:flutter/material.dart';

/// What a lesson block is.
enum LessonBlockKind { paragraph, heading, tip, warning, bullets, steps, compare, template }

/// One piece of a lesson: text, a list, a before/after comparison or a copy-ready template.
class LessonBlock {
  final LessonBlockKind kind;
  final String text;
  final List<String> items;
  final String bad;
  final String good;
  final String why;

  const LessonBlock._(this.kind, {this.text = '', this.items = const [], this.bad = '', this.good = '', this.why = ''});

  const LessonBlock.p(String text) : this._(LessonBlockKind.paragraph, text: text);
  const LessonBlock.h(String text) : this._(LessonBlockKind.heading, text: text);
  const LessonBlock.tip(String text) : this._(LessonBlockKind.tip, text: text);
  const LessonBlock.warn(String text) : this._(LessonBlockKind.warning, text: text);
  const LessonBlock.bullets(List<String> items) : this._(LessonBlockKind.bullets, items: items);
  const LessonBlock.steps(List<String> items) : this._(LessonBlockKind.steps, items: items);
  const LessonBlock.compare({required String bad, required String good, required String why}) : this._(LessonBlockKind.compare, bad: bad, good: good, why: why);
  const LessonBlock.template(String label, String text) : this._(LessonBlockKind.template, text: text, why: label);
}

/// A multiple-choice check at the end of a lesson.
class QuizQuestion {
  final String question;
  final List<String> options;
  final int answer;
  final String why;
  const QuizQuestion(this.question, this.options, this.answer, this.why);
}

class Lesson {
  final String id;
  final int module;
  final String title;
  final int minutes;
  final IconData icon;
  final String summary;
  final List<LessonBlock> blocks;
  final List<QuizQuestion> quiz;
  final String practiceTitle;
  final String practiceBrief;
  final String practiceStarter;

  /// Parts the analyzer should find in the learner's attempt: role, context, task, constraints, output, examples.
  final List<String> practiceGoals;
  const Lesson({
    required this.id,
    required this.module,
    required this.title,
    required this.minutes,
    required this.icon,
    required this.summary,
    required this.blocks,
    required this.quiz,
    required this.practiceTitle,
    required this.practiceBrief,
    required this.practiceStarter,
    required this.practiceGoals,
  });
}

class LessonModule {
  final String title;
  final String subtitle;
  final IconData icon;
  const LessonModule(this.title, this.subtitle, this.icon);
}

const List<LessonModule> kLessonModules = [
  LessonModule('Start here', 'Understand what you are talking to', Icons.flag_outlined),
  LessonModule('Core craft', 'The habits behind every good prompt', Icons.construction_outlined),
  LessonModule('Power techniques', 'Better results on harder tasks', Icons.bolt_outlined),
  LessonModule('Work like a pro', 'Reuse, test and stay safe', Icons.workspace_premium_outlined),
];

/// The first thing a complete beginner reads: what prompting is, in plain words.
const List<String> kAcademyIntro = [
  'An AI model is like a very fast, very literal helper. It has read a huge amount of text, but it knows nothing about you, your class, your job or what you want until you say so.',
  'A prompt is simply the message you give it. Better messages get better answers — and writing them is a skill anyone can learn in an afternoon.',
  'Prompt engineering is the habit of writing, testing and improving prompts on purpose instead of hoping for luck.',
];

const List<Lesson> kLessons = [
  // ---------------------------------------------------------------- 1
  Lesson(
    id: 'what-is-a-prompt',
    module: 0,
    title: 'What a prompt really is',
    minutes: 4,
    icon: Icons.chat_bubble_outline,
    summary: 'The one idea that makes every later lesson easy.',
    blocks: [
      LessonBlock.p('A prompt is the message you give an AI so it can do something for you: answer a question, write an email, fix code, plan a trip. The AI never sees your mind, your screen or your plans. It only sees the words you wrote.'),
      LessonBlock.h('Think of a very fast, very literal intern'),
      LessonBlock.p('Imagine a brilliant new intern on their first day. They have read almost everything and work in seconds, but they know nothing about you, your audience or what “done” looks like. Anything you leave out, they will guess.'),
      LessonBlock.compare(
        bad: 'Write about dogs.',
        good: 'Write a friendly 120-word paragraph for 8-year-olds explaining why dogs wag their tails. End with one fun fact.',
        why: 'The second version says who it is for, how long it should be, what tone to use and how to finish. Nothing is left to guesswork.',
      ),
      LessonBlock.h('The golden rule'),
      LessonBlock.tip('If a smart stranger could not do the task from your message alone, the AI cannot either.'),
      LessonBlock.bullets([
        'Say what you want done (the task).',
        'Say who it is for and why (the context).',
        'Say what the answer should look like (the format).',
      ]),
      LessonBlock.warn('AI can sound confident and still be wrong. For facts, numbers, laws or health, always check the important details yourself.'),
    ],
    quiz: [
      QuizQuestion('What does an AI model actually see when you send a prompt?', ['Your screen and your intentions', 'Only the words you give it (plus the conversation so far)', 'Everything on your phone', 'Your past projects'], 1, 'It only has the text in front of it, so anything important has to be written down.'),
      QuizQuestion('Which prompt will usually give a better answer?', ['Write about dogs.', 'Write a friendly 120-word paragraph for 8-year-olds about why dogs wag their tails.'], 1, 'It names the audience, length and tone. The AI does not need to guess.'),
      QuizQuestion('A longer prompt is always better. True or false?', ['True — more words always help', 'False — clear and specific beats long'], 1, 'Length is not the goal. Every sentence should add something the AI needs.'),
    ],
    practiceTitle: 'Rescue a vague prompt',
    practiceBrief: 'Rewrite this so a stranger could do it. Say what the task is and what the answer should look like. Use the labels Task: and Output format: so each part is easy to see.',
    practiceStarter: 'Write about dogs.',
    practiceGoals: ['task', 'output'],
  ),

  // ---------------------------------------------------------------- 2
  Lesson(
    id: 'how-ai-reads',
    module: 0,
    title: 'How AI reads your words',
    minutes: 5,
    icon: Icons.memory_outlined,
    summary: 'Tokens, memory limits and why answers vary.',
    blocks: [
      LessonBlock.p('Models do not read letters or whole words. They split text into small pieces called tokens — in English roughly three-quarters of a word each. Tokens matter because every model can only hold a limited amount at once. That limit is called the context window.'),
      LessonBlock.bullets([
        '100 English words are about 130 tokens.',
        'The context window holds your prompt, the whole conversation so far and the reply.',
        'When it fills up, the oldest parts can be forgotten.',
      ]),
      LessonBlock.tip('The token counter in the editor shows how big your prompt is, so you can see when it is getting heavy.'),
      LessonBlock.h('Why the same prompt can give different answers'),
      LessonBlock.p('The AI chooses each next piece of text from several likely options, with a little built-in randomness. Ask twice and you may get two different but reasonable answers. If a result is almost right, change the prompt instead of just retrying and hoping.'),
      LessonBlock.h('Where you put things matters'),
      LessonBlock.p('Models tend to pay the most attention to the start and the end of a long prompt. Put the main instruction first. If one thing must not be missed, repeat it at the end.'),
      LessonBlock.warn('Never paste passwords, private keys or other people’s personal details into a prompt unless you are sure where that text is stored.'),
    ],
    quiz: [
      QuizQuestion('What is a token?', ['A password', 'A small piece of text the model reads (about three-quarters of a word)', 'A type of file', 'A paid credit'], 1, 'Tokens are the pieces text is cut into before the model reads it.'),
      QuizQuestion('What can happen when a conversation grows past the context window?', ['The AI gets smarter', 'The oldest parts can be forgotten', 'Nothing at all', 'The AI stops answering forever'], 1, 'The window is the model’s working memory. Old text falls out when it is full.'),
      QuizQuestion('Where should the most important instruction go in a long prompt?', ['Hidden in the middle', 'At the start, and repeated at the end if it is critical', 'Nowhere — the AI will guess', 'In another language'], 1, 'The beginning and the end get the most attention.'),
    ],
    practiceTitle: 'Put the main job first',
    practiceBrief: 'Start with one clear Task: line, then add one limit using Constraints: (for example a word count). Keep the main instruction at the top.',
    practiceStarter: 'Summarize the text below.',
    practiceGoals: ['task', 'constraints'],
  ),

  // ---------------------------------------------------------------- 3
  Lesson(
    id: 'six-parts',
    module: 1,
    title: 'The 6 parts of a great prompt',
    minutes: 6,
    icon: Icons.extension_outlined,
    summary: 'Role, context, task, constraints, format, examples.',
    blocks: [
      LessonBlock.p('Strong prompts are built from a few simple parts. You do not need all six every time, but knowing them lets you fix almost any weak prompt.'),
      LessonBlock.bullets([
        'Role — who the AI should be. “You are a patient maths tutor.”',
        'Context — the background it cannot know. “Context: the student is 14 and finds fractions hard.”',
        'Task — the one thing to do. “Task: explain how to add fractions.”',
        'Constraints — limits and rules. “Constraints: under 150 words, no jargon.”',
        'Output format — the shape of the answer. “Output format: 3 numbered steps, then one practice question.”',
        'Examples — show what good looks like. “Example: 1/2 + 1/4 = 3/4 because …”',
      ]),
      LessonBlock.template('The template', 'You are {{role}}.\nContext: {{background}}\nTask: {{what to do}}\nConstraints: {{limits}}\nOutput format: {{shape of the answer}}\nExample: {{one sample}}'),
      LessonBlock.compare(
        bad: 'Help me with my essay.',
        good: 'You are a writing coach for high-school students.\nContext: my essay argues that school should start later. It is 400 words.\nTask: point out the 3 weakest sentences.\nConstraints: be kind, do not rewrite them.\nOutput format: a numbered list with one reason each.',
        why: 'Every missing part in the first version would have been a guess. Each part in the second version removes one guess.',
      ),
      LessonBlock.tip('Keep one idea per line. Short labelled lines are easy to scan, reuse and debug.'),
      LessonBlock.tip('In this app, type the labels (Task:, Constraints:, …). The editor score then shows which parts you already have.'),
    ],
    quiz: [
      QuizQuestion('Which part tells the AI what shape the answer should take, such as a table or 3 bullets?', ['Role', 'Context', 'Output format', 'Examples'], 2, 'Output format describes the shape of the reply.'),
      QuizQuestion('“Keep it under 100 words” belongs in which part?', ['Constraints', 'Role', 'Context', 'Task'], 0, 'Limits and rules are constraints.'),
      QuizQuestion('Which part holds background the AI cannot know unless you say so?', ['Task', 'Context', 'Format', 'Role'], 1, 'Context carries the facts about your situation.'),
    ],
    practiceTitle: 'Build a prompt with every part',
    practiceBrief: 'Turn the one-line request into a full prompt: a role (“You are …”), Context:, Task:, Constraints: and Output format:.',
    practiceStarter: 'Help me with my essay.',
    practiceGoals: ['role', 'context', 'task', 'constraints', 'output'],
  ),

  // ---------------------------------------------------------------- 4
  Lesson(
    id: 'be-specific',
    module: 1,
    title: 'Be specific: kill the vague words',
    minutes: 5,
    icon: Icons.center_focus_strong_outlined,
    summary: 'Swap “better” and “some” for things you can measure.',
    blocks: [
      LessonBlock.p('Words like improve, better, good, nice, handle and some feel clear to you because you know what you mean. The AI does not. Replace each one with something it can measure or check.'),
      LessonBlock.compare(
        bad: 'Make this email better.',
        good: 'Rewrite this email so it is under 90 words, polite but direct, and ends with one clear question about the deadline.',
        why: '“Better” could mean shorter, friendlier or more formal. The second version says exactly which.',
      ),
      LessonBlock.h('Swap vague for precise'),
      LessonBlock.bullets([
        'better → shorter, friendlier or more formal (choose one)',
        'soon → by Friday, 5 pm',
        'some → exactly 3',
        'good → say what good means: accurate, short, fun?',
      ]),
      LessonBlock.h('Name your reader'),
      LessonBlock.p('The same topic needs different words for a 6-year-old, a doctor and your boss. Always say who will read the result.'),
      LessonBlock.h('One instruction per sentence'),
      LessonBlock.p('Long sentences hide requirements. Use short lines or a numbered list so nothing gets skipped.'),
      LessonBlock.tip('Numbers beat adjectives: “3 bullet points” is clearer than “a few points”.'),
    ],
    quiz: [
      QuizQuestion('Which instruction is the most specific?', ['Make it shorter.', 'Cut it to 80 words and keep the last sentence.', 'Make it better.'], 1, 'It gives a number and a clear rule.'),
      QuizQuestion('What is wrong with the word “improve” on its own?', ['Nothing', 'It does not say what should change or how to tell it worked', 'It is too long'], 1, 'Vague verbs leave the AI guessing what “better” means.'),
      QuizQuestion('How do you stop the AI from skipping a requirement?', ['Put all requirements in one long sentence', 'List them as short lines or numbered steps', 'Use capital letters'], 1, 'Short separate lines are much harder to miss.'),
    ],
    practiceTitle: 'Make the vague precise',
    practiceBrief: 'Rewrite the request with a Task:, at least one number or limit (Constraints:) and a clear Output format:.',
    practiceStarter: 'Make this email better.',
    practiceGoals: ['task', 'constraints', 'output'],
  ),

  // ---------------------------------------------------------------- 5
  Lesson(
    id: 'show-examples',
    module: 1,
    title: 'Show, don’t just tell: examples',
    minutes: 5,
    icon: Icons.visibility_outlined,
    summary: 'The fastest way to get the style you want.',
    blocks: [
      LessonBlock.p('Sometimes the quickest way to get the style you want is to show one or two examples. Giving examples is called few-shot prompting. Giving none is called zero-shot.'),
      LessonBlock.compare(
        bad: 'Write product names for a tea shop.',
        good: 'Task: suggest 5 names for a tea shop.\nExamples of the style I like: Steep & Co, Leaf Letter.\nOutput format: a numbered list, one name per line.',
        why: 'The examples show the length, the playfulness and the pattern. A description would take a paragraph.',
      ),
      LessonBlock.bullets([
        'One to three examples is usually plenty.',
        'Make examples different from each other, so the AI sees the pattern and not a copy.',
        'Label them clearly: Example:, Input:, Output:.',
      ]),
      LessonBlock.template('A classifier pattern', 'Task: classify the review as Positive, Negative or Neutral.\nExample: Input: "Loved it!" Output: Positive\nExample: Input: "Arrived broken." Output: Negative\nInput: {{new review}}\nOutput:'),
      LessonBlock.warn('The AI may copy your example too closely. Say “do not reuse these names” or “use them only for style”.'),
    ],
    quiz: [
      QuizQuestion('What is few-shot prompting?', ['Asking very short questions', 'Giving the AI a few examples of what you want', 'Using a small model'], 1, 'Few-shot means including a few worked examples.'),
      QuizQuestion('How many examples are usually enough?', ['One to three', 'Fifty', 'Exactly ten'], 0, 'A few varied examples show the pattern without crowding the prompt.'),
      QuizQuestion('What is a common risk of examples?', ['The AI copies them too closely', 'The AI refuses to work', 'The prompt becomes illegal'], 0, 'Tell the AI whether to copy the style or the content.'),
    ],
    practiceTitle: 'Teach by example',
    practiceBrief: 'Add a Task:, an Example: line showing the style you want, and an Output format:.',
    practiceStarter: 'Write product names for a tea shop.',
    practiceGoals: ['task', 'examples', 'output'],
  ),

  // ---------------------------------------------------------------- 6
  Lesson(
    id: 'control-output',
    module: 1,
    title: 'Control the output: format and length',
    minutes: 5,
    icon: Icons.table_chart_outlined,
    summary: 'Ask for exactly the shape you can use.',
    blocks: [
      LessonBlock.p('If you do not say what the answer should look like, you get whatever the AI feels like: a long essay, a list, a lecture. Tell it the shape.'),
      LessonBlock.bullets([
        'Length: “in 3 sentences”, “under 120 words”.',
        'Shape: “as a table with columns Name and Price”, “as numbered steps”.',
        'Voice: “friendly”, “formal”, “like a news presenter”.',
        'Level: “for a 10-year-old”, “for an expert”.',
        'Machine-readable: “return only valid JSON with the keys title and summary”.',
      ]),
      LessonBlock.template('A table request', 'Output format: a table with columns {{column 1}}, {{column 2}}, {{column 3}}. No text before or after the table.'),
      LessonBlock.compare(
        bad: 'Give me study tips.',
        good: 'Give me 5 study tips for exams.\nOutput format: a numbered list, each tip at most 12 words, then one bonus tip in bold.',
        why: 'The second version fixes the count, the length and the layout, so the answer is ready to use.',
      ),
      LessonBlock.tip('If you will paste the answer into code or a spreadsheet, ask for “only JSON” or “only CSV” and add “no extra commentary”.'),
      LessonBlock.warn('Asking for “very detailed” and “under 50 words” at once is a contradiction. The analyzer flags clashes like this.'),
    ],
    quiz: [
      QuizQuestion('Which request asks for machine-readable output?', ['Tell me a story.', 'Return only valid JSON with the keys name and age.', 'Be creative.'], 1, 'JSON with named keys can be read by a program.'),
      QuizQuestion('Which phrase stops the AI from adding chatty extra text?', ['No text before or after the table.', 'Be nice.', 'Take your time.'], 0, 'Say exactly what must not appear.'),
      QuizQuestion('Why give numbers like “5 tips, 12 words each”?', ['It makes the AI slower', 'The answer comes back the right size and shape', 'It is required by the app'], 1, 'Numbers turn a fuzzy request into something checkable.'),
    ],
    practiceTitle: 'Order the exact shape',
    practiceBrief: 'Add a Task:, a limit with Constraints: and a precise Output format: (a list, a table or steps).',
    practiceStarter: 'Give me study tips.',
    practiceGoals: ['task', 'constraints', 'output'],
  ),

  // ---------------------------------------------------------------- 7
  Lesson(
    id: 'step-by-step',
    module: 2,
    title: 'Make it think: step-by-step reasoning',
    minutes: 5,
    icon: Icons.psychology_alt_outlined,
    summary: 'Better answers for maths, logic and decisions.',
    blocks: [
      LessonBlock.p('For maths, logic, planning or comparing options, models do better when they work through the problem in steps instead of jumping to an answer. Asking for this is called chain-of-thought prompting.'),
      LessonBlock.compare(
        bad: 'Which plan is cheaper?',
        good: 'Compare Plan A (₹499 per month, 20 GB) and Plan B (₹349 per month, 10 GB).\nTask: work out the cost per GB for each, step by step, then recommend one for someone who uses about 12 GB.\nOutput format: the steps, then “Final answer:” on its own line.',
        why: 'The steps stop the AI from guessing, and the “Final answer:” line makes the result easy to find.',
      ),
      LessonBlock.h('Useful phrases'),
      LessonBlock.bullets([
        'Think step by step before answering.',
        'List your assumptions first.',
        'Show the calculation, then give the final answer on its own line.',
        'Check your answer before you finish.',
      ]),
      LessonBlock.tip('Ask for the final answer on its own line, such as “Final answer:”, so you do not have to hunt for it.'),
      LessonBlock.warn('Reasoning steps cost extra tokens and time. For simple jobs (a fact, a quick rewrite) skip them.'),
    ],
    quiz: [
      QuizQuestion('When does step-by-step reasoning help most?', ['Maths, logic and multi-part decisions', 'Saying hello', 'Spelling one word'], 0, 'Hard problems benefit from working in stages.'),
      QuizQuestion('Which phrase asks for reasoning?', ['Be quick.', 'Think step by step before answering.', 'Use fewer words.'], 1, 'That phrase invites the model to show its working.'),
      QuizQuestion('When should you skip it?', ['For simple, one-step jobs', 'For every maths problem', 'When the task is a decision'], 0, 'Extra steps add cost without adding value on easy tasks.'),
    ],
    practiceTitle: 'Ask for the working',
    practiceBrief: 'Add a Task: that asks for steps, and an Output format: that puts the Final answer: on its own line.',
    practiceStarter: 'Which phone plan is cheaper?',
    practiceGoals: ['task', 'output'],
  ),

  // ---------------------------------------------------------------- 8
  Lesson(
    id: 'refine-loop',
    module: 2,
    title: 'Iterate: the refine loop',
    minutes: 5,
    icon: Icons.loop,
    summary: 'How professionals reach a prompt that works.',
    blocks: [
      LessonBlock.p('Nobody writes the perfect prompt first time. Professionals run a loop: write, test, read the result, fix one thing, test again.'),
      LessonBlock.steps([
        'Run the prompt and read the answer like a teacher marking homework.',
        'Find the single biggest gap: wrong tone? too long? missing facts?',
        'Fix that one thing in the prompt — not just in your head.',
        'Run it again and compare with the last answer.',
        'Save the version that works.',
      ]),
      LessonBlock.tip('Change one thing at a time. If you change five, you will not know which one helped.'),
      LessonBlock.h('Let the AI check its own work'),
      LessonBlock.template('A self-review line', 'Draft the answer. Then review your draft against my constraints, list anything it breaks, and give a corrected final version.'),
      LessonBlock.tip('In this app, History keeps versions of every prompt, so you can go back to the one that worked.'),
    ],
    quiz: [
      QuizQuestion('Why change only one thing at a time?', ['It is faster to type', 'You can tell which change made the difference', 'The app requires it'], 1, 'One change per test makes cause and effect clear.'),
      QuizQuestion('What is the best first step after a disappointing answer?', ['Retry ten times', 'Read it and find the biggest gap', 'Delete the prompt'], 1, 'Diagnose before you fix.'),
      QuizQuestion('What is a self-review line for?', ['It makes the AI check its draft against your rules', 'It saves the file', 'It translates the text'], 0, 'The AI audits its own draft and corrects it.'),
    ],
    practiceTitle: 'Add a self-review',
    practiceBrief: 'Write a Task: and Constraints:, then add a line telling the AI to review its own draft against the constraints.',
    practiceStarter: 'Write an announcement for the school fair.',
    practiceGoals: ['task', 'constraints'],
  ),

  // ---------------------------------------------------------------- 9
  Lesson(
    id: 'prompt-chains',
    module: 2,
    title: 'Split big jobs into a chain',
    minutes: 5,
    icon: Icons.account_tree_outlined,
    summary: 'One small prompt per step, each feeding the next.',
    blocks: [
      LessonBlock.p('Big tasks fail when you ask for everything at once. A prompt chain breaks the job into small steps. The output of one prompt becomes the input of the next.'),
      LessonBlock.steps([
        'Research — list the 8 most important questions about {{topic}}.',
        'Answer — answer each question briefly, using {{previous_output}}.',
        'Plan — turn the answers into a 5-step action plan.',
      ]),
      LessonBlock.tip('Each step does one job and is easy to test. If step 2 is weak, fix only step 2.'),
      LessonBlock.h('When to use a chain'),
      LessonBlock.bullets([
        'The task has clearly different phases, such as research, then write, then check.',
        'One prompt keeps getting too long or confused.',
        'You want to reuse the middle step somewhere else.',
      ]),
      LessonBlock.tip('Build chains on the Chains page: pick saved prompts as steps and use {{previous_output}} to pass results along.'),
    ],
    quiz: [
      QuizQuestion('What is a prompt chain?', ['A very long prompt', 'Several small prompts where each output feeds the next', 'A list of favourite prompts'], 1, 'Each step hands its result to the next.'),
      QuizQuestion('If step 2 of a chain gives weak results, what do you do?', ['Rewrite the whole chain', 'Improve only step 2', 'Give up'], 1, 'Small steps are easy to fix one at a time.'),
      QuizQuestion('Which task suits a chain?', ['Research, then write, then check', 'Say hi', 'Fix one typo'], 0, 'Different phases are a natural fit for separate steps.'),
    ],
    practiceTitle: 'Write step 1 of a chain',
    practiceBrief: 'Write only the first step of a chain for planning a science fair: a Task: for the research step and an Output format: that the next step can use.',
    practiceStarter: 'Plan a school science fair.',
    practiceGoals: ['task', 'output'],
  ),

  // ---------------------------------------------------------------- 10
  Lesson(
    id: 'templates-variables',
    module: 3,
    title: 'Templates, variables and shortcuts',
    minutes: 5,
    icon: Icons.data_object,
    summary: 'Write it once, reuse it forever.',
    blocks: [
      LessonBlock.p('When you use a prompt more than twice, turn it into a template: replace the parts that change with {{variables}}.'),
      LessonBlock.template('A reusable email template', 'Task: write a {{tone}} email to {{person}} about {{topic}}.\nConstraints: under {{limit}} words.\nOutput format: a subject line, then the body.'),
      LessonBlock.bullets([
        'Name variables clearly: {{customer_name}} is better than {{x}}.',
        'One variable per idea.',
        'Keep the fixed text short and the variables obvious.',
      ]),
      LessonBlock.h('Shortcuts: tiny reusable pieces'),
      LessonBlock.p('A shortcut (type / in the editor) drops a saved snippet — like your favourite Constraints block — into any prompt. Templates are whole prompts; shortcuts are the building blocks.'),
      LessonBlock.tip('Use Patterns for proven structures, Templates for ready-to-fill prompts and Shortcuts for small pieces you retype often.'),
    ],
    quiz: [
      QuizQuestion('What is a variable in a template?', ['A part that changes each time, written like {{name}}', 'A spelling mistake', 'A kind of file'], 0, 'Variables mark the blanks you fill in each time.'),
      QuizQuestion('Which is the better variable name?', ['{{x}}', '{{customer_name}}', '{{1}}'], 1, 'A clear name tells you what to fill in.'),
      QuizQuestion('What is the difference between a template and a shortcut?', ['Templates are whole prompts; shortcuts are small reusable pieces', 'They are the same', 'Shortcuts are only for code'], 0, 'Use each for the right size of reuse.'),
    ],
    practiceTitle: 'Turn it into a template',
    practiceBrief: 'Rewrite the request with {{variables}} for the parts that change. Add Task:, Constraints: and Output format: lines.',
    practiceStarter: 'Write a polite email to my teacher about the homework deadline.',
    practiceGoals: ['task', 'constraints', 'output'],
  ),

  // ---------------------------------------------------------------- 11
  Lesson(
    id: 'test-and-version',
    module: 3,
    title: 'Test, compare and version your prompts',
    minutes: 5,
    icon: Icons.fact_check_outlined,
    summary: 'Know your prompt works before you rely on it.',
    blocks: [
      LessonBlock.p('A prompt that works once may fail on the next input. Before you trust a prompt, test it on a few different inputs.'),
      LessonBlock.bullets([
        'A normal input.',
        'A tricky input (unusual wording, missing details).',
        'An empty or very short input.',
        'A very long input.',
      ]),
      LessonBlock.tip('Try at least three different inputs. Two that work and one that breaks teaches you the most.'),
      LessonBlock.h('Keep versions'),
      LessonBlock.p('Save a version before a big change. If the new wording is worse, you can restore the old one in a tap, and compare the two to see what changed.'),
      LessonBlock.tip('The analyzer score is a quick checklist, not a judge. A high score means the parts are present; only testing shows that it works.'),
    ],
    quiz: [
      QuizQuestion('How many different inputs should you test before trusting a prompt?', ['One', 'At least three, including a tricky one', 'None'], 1, 'Variety exposes weak spots.'),
      QuizQuestion('Why save a version before a big change?', ['So you can go back if the new one is worse', 'It makes the prompt shorter', 'It is required'], 0, 'Versions make experiments safe.'),
      QuizQuestion('What does a high analyzer score prove?', ['The prompt always works', 'The key parts are present — you still need to test it', 'The AI agrees'], 1, 'The score checks structure, not results.'),
    ],
    practiceTitle: 'Write a testable prompt',
    practiceBrief: 'Write a prompt with a clear Task:, a Constraints: line and an Output format: so you can check each part of the result.',
    practiceStarter: 'Summarize the text below in 3 bullet points.',
    practiceGoals: ['task', 'output', 'constraints'],
  ),

  // ---------------------------------------------------------------- 12
  Lesson(
    id: 'safe-and-honest',
    module: 3,
    title: 'Stay safe, honest and in control',
    minutes: 5,
    icon: Icons.shield_outlined,
    summary: 'Hallucinations, privacy and hidden instructions.',
    blocks: [
      LessonBlock.p('AI sometimes invents facts, quotes and links that look completely real. This is called hallucination. It is not lying on purpose; the model is predicting text that sounds right.'),
      LessonBlock.bullets([
        'Tell it to say “I don’t know” when it is unsure.',
        'Ask for sources, then check them yourself.',
        'Never paste secrets or other people’s private data.',
        'Be careful with text pasted from the web: it can contain hidden instructions (prompt injection).',
      ]),
      LessonBlock.compare(
        bad: 'Give me the exact law about this.',
        good: 'Explain the general idea in simple words. If you are not sure about a detail, say “I am not sure” instead of guessing, and list what I should check with an official source.',
        why: 'The second version allows the AI to admit doubt and tells you what to verify.',
      ),
      LessonBlock.warn('For health, legal or money decisions, use AI to understand and prepare, then confirm with a real professional or an official source.'),
      LessonBlock.tip('Add “If you are unsure, say so.” to any factual prompt. It reduces confident guessing.'),
    ],
    quiz: [
      QuizQuestion('What is a hallucination?', ['A confident answer containing invented facts', 'A slow reply', 'A long prompt'], 0, 'The text sounds right but is not true.'),
      QuizQuestion('Which line reduces confident guessing?', ['Answer fast.', 'If you are unsure, say so.', 'Be creative.'], 1, 'It gives the model permission to admit doubt.'),
      QuizQuestion('What should you do before acting on an AI answer about health or money?', ['Trust it fully', 'Check with a professional or official source', 'Share it widely'], 1, 'AI helps you prepare; experts and official sources decide.'),
    ],
    practiceTitle: 'Ask for an honest answer',
    practiceBrief: 'Rewrite the request with a Task: and a Constraints: line that tells the AI to say when it is unsure and to list what to verify.',
    practiceStarter: 'Tell me the exact rules for this exam.',
    practiceGoals: ['task', 'constraints'],
  ),
];

// -------------------------------------------------------------------- cheat sheet

class PromptFormula {
  final String name;
  final String tagline;
  final String template;
  const PromptFormula(this.name, this.tagline, this.template);
}

const List<PromptFormula> kFormulas = [
  PromptFormula('RTF', 'Role · Task · Format — the quickest good prompt', 'You are {{role}}.\nTask: {{what to do}}\nOutput format: {{shape of the answer}}'),
  PromptFormula('Full spec', 'Everything the AI needs, in labelled lines', 'You are {{role}}.\nContext: {{background}}\nTask: {{what to do}}\nConstraints: {{limits}}\nOutput format: {{shape of the answer}}\nExample: {{one sample}}'),
  PromptFormula('CO-STAR', 'Context, Objective, Style, Tone, Audience, Response', 'Context: {{background}}\nTask: {{objective}}\nStyle: {{writing style}}\nTone: {{tone}}\nAudience: {{who will read it}}\nOutput format: {{response format}}'),
  PromptFormula('Explain simply', 'For learning anything new', 'You are a friendly teacher.\nTask: explain {{topic}} to {{audience}} using one everyday analogy.\nConstraints: no jargon, under 150 words.\nOutput format: the analogy, then 3 key points as bullets.'),
  PromptFormula('Rewrite', 'Improve text without losing meaning', 'Task: rewrite the text below so it is {{goal, e.g. shorter and friendlier}}.\nConstraints: keep the meaning, keep names and numbers unchanged.\nOutput format: only the rewritten text.\nText: {{paste text}}'),
  PromptFormula('Summarize', 'Long text into the key points', 'Task: summarize the text below for {{audience}}.\nConstraints: at most {{number}} bullet points, each under 15 words.\nOutput format: bullet list, then one line starting “So what:”.\nText: {{paste text}}'),
  PromptFormula('Decide', 'Compare options with reasons', 'Context: {{situation}}\nTask: compare {{option A}} and {{option B}} step by step, then recommend one.\nConstraints: say what you are assuming.\nOutput format: a table of pros and cons, then “Final answer:” on its own line.'),
  PromptFormula('Study helper', 'Turn notes into practice', 'You are a patient tutor for {{subject}}.\nTask: make {{number}} practice questions from the notes below, easy to hard.\nOutput format: numbered questions, then an answer key at the end.\nNotes: {{paste notes}}'),
];

class FixItem {
  final String before;
  final String after;
  final String lesson;
  const FixItem(this.before, this.after, this.lesson);
}

const List<FixItem> kFixGallery = [
  FixItem('Fix my code.', 'Task: find the bug in the Python function below.\nContext: it should return the average of a list but crashes on an empty list.\nOutput format: the corrected code, then one sentence explaining the fix.', 'Add context and a format'),
  FixItem('Write a poem.', 'Write a 4-line rhyming poem for a 7-year-old about a sleepy cat. Tone: playful.', 'Say who it is for, how long, what tone'),
  FixItem('Summarize this.', 'Summarize the article below in 3 bullet points of at most 15 words each, for a busy manager.', 'Give numbers and an audience'),
  FixItem('Give me ideas.', 'Task: give 8 ideas for a school science project about water.\nConstraints: cost under ₹200, doable in a weekend.\nOutput format: a table with Idea, Materials and Time.', 'Add limits and a table'),
  FixItem('Explain AI.', 'Explain what AI is to a 12-year-old in 5 sentences, using one everyday analogy.', 'Name the reader and the length'),
  FixItem('Make a plan.', 'Make a 7-day revision plan for Class 11 maths.\nContext: 2 hours per day; weak at calculus.\nOutput format: a table by day.', 'Add context and a layout'),
  FixItem('Translate this.', 'Translate the text below from English to Bengali in a polite, natural tone. Keep names unchanged. Return only the translation.', 'Say tone and what to leave out'),
  FixItem('Write an email.', 'Write a polite email to my teacher asking for a 2-day extension on my project because I was ill. Under 100 words.', 'Give the purpose, reason and length'),
];

const List<MapEntry<String, String>> kWordSwaps = [
  MapEntry('better', 'shorter · clearer · friendlier (pick one)'),
  MapEntry('soon', 'by Friday, 5 pm'),
  MapEntry('some / a few', 'exactly 3'),
  MapEntry('good', 'accurate · short · fun — say which'),
  MapEntry('improve', 'fix the grammar · cut 30% · add an example'),
  MapEntry('handle', 'reply to · sort into · summarize'),
  MapEntry('etc.', 'list every item you mean'),
  MapEntry('make it nice', 'warm, polite, no slang'),
];

// -------------------------------------------------------------------- glossary

class GlossaryTerm {
  final String term;
  final String meaning;
  const GlossaryTerm(this.term, this.meaning);
}

const List<GlossaryTerm> kGlossary = [
  GlossaryTerm('Prompt', 'The message you give an AI so it can do something for you.'),
  GlossaryTerm('Prompt engineering', 'Writing, testing and improving prompts on purpose to get reliable results.'),
  GlossaryTerm('Model', 'The AI system that reads your prompt and writes the reply.'),
  GlossaryTerm('LLM (large language model)', 'A model trained on huge amounts of text to predict and write language.'),
  GlossaryTerm('Token', 'A small piece of text a model reads. About three-quarters of an English word.'),
  GlossaryTerm('Context window', 'How much text a model can hold at once: your prompt, the conversation and the reply.'),
  GlossaryTerm('System prompt', 'Hidden standing instructions that set a model’s behaviour before you type anything.'),
  GlossaryTerm('Role prompt', 'Telling the AI who to be, such as “You are a careful maths tutor”.'),
  GlossaryTerm('Context', 'Background facts the AI needs but cannot know unless you say them.'),
  GlossaryTerm('Constraint', 'A limit or rule the answer must follow, like a word count or things to avoid.'),
  GlossaryTerm('Output format', 'The shape of the answer you want: a table, bullets, JSON, steps.'),
  GlossaryTerm('Zero-shot', 'Asking the AI to do a task without giving any examples.'),
  GlossaryTerm('Few-shot', 'Giving a few examples so the AI copies the pattern.'),
  GlossaryTerm('Chain-of-thought', 'Asking the AI to reason step by step before the final answer.'),
  GlossaryTerm('Prompt chain', 'Several small prompts where each output feeds the next.'),
  GlossaryTerm('Template', 'A reusable prompt with {{variables}} for the parts that change.'),
  GlossaryTerm('Variable', 'A blank in a template, written like {{topic}}, that you fill in each time.'),
  GlossaryTerm('Temperature', 'A setting for how adventurous the model is. Low is steady, high is more varied.'),
  GlossaryTerm('Hallucination', 'A confident answer that contains invented facts, quotes or links.'),
  GlossaryTerm('Prompt injection', 'Hidden instructions in pasted text that try to take over what the AI does.'),
  GlossaryTerm('Guardrail', 'A rule or check that keeps an AI’s answers safe and on topic.'),
  GlossaryTerm('Iteration', 'Improving a prompt in small rounds: run, read, fix one thing, run again.'),
  GlossaryTerm('Fine-tuning', 'Training a model further on your own examples so it behaves a certain way.'),
  GlossaryTerm('RAG', 'Retrieval-augmented generation: the AI looks up your documents first, then answers using them.'),
  GlossaryTerm('Agent', 'An AI that can plan steps and use tools (search, files, code) to reach a goal.'),
  GlossaryTerm('Multimodal', 'A model that can work with more than text, such as images or audio.'),
];
