#!/usr/bin/env node
/**
 * Reproducible curriculum export & enrichment pipeline for haskell-learning-ipados.
 *
 * Reads ONLY from /home/antigravity/michaelshu1022-boop/haskell-learning (never mutates it)
 * and writes validated iPadOS app resources under:
 *   - HaskellLearning/Resources/Data/
 *   - HaskellLearning/Resources/JS/ghci-offline-core.js
 *   - HaskellLearning/Resources/Media/
 *
 * Uses Node.js 22 built-in `module.stripTypeScriptTypes` — zero npm dependencies required.
 */

import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const TARGET_ROOT = path.resolve(__dirname, '..');
const SOURCE_ROOT = path.resolve(TARGET_ROOT, '../haskell-learning');

const DATA_OUT_DIR = path.join(TARGET_ROOT, 'HaskellLearning/Resources/Data');
const JS_OUT_DIR = path.join(TARGET_ROOT, 'HaskellLearning/Resources/JS');
const MEDIA_OUT_DIR = path.join(TARGET_ROOT, 'HaskellLearning/Resources/Media');

fs.mkdirSync(DATA_OUT_DIR, { recursive: true });
fs.mkdirSync(JS_OUT_DIR, { recursive: true });
fs.mkdirSync(MEDIA_OUT_DIR, { recursive: true });

/**
 * Load a TypeScript data module from SOURCE_ROOT in an isolated VM context
 * after stripping TypeScript syntax and import statements.
 */
function loadTsDataModule(relPath, extraGlobals = {}) {
  const absPath = path.join(SOURCE_ROOT, relPath);
  let code = fs.readFileSync(absPath, 'utf8');
  // Remove static ES import statements (data files only import types or vue's `ref`)
  code = code.replace(/^import\s+[\s\S]*?from\s+['"][^'"]+['"];?\s*$/gm, '');
  let js = stripTypeScriptTypes(code, { mode: 'transform' });

  const exportedNames = [];
  js = js.replace(/^export\s+(const|let|var|function)\s+([A-Za-z0-9_$]+)/gm, (_, kw, name) => {
    exportedNames.push(name);
    return `${kw} ${name}`;
  });
  js = js.replace(/^export\s+\{[\s\S]*?\};?\s*$/gm, '');
  js += `\nmodule.exports = { ${exportedNames.join(', ')} };\n`;

  const mod = { exports: {} };
  const sandbox = vm.createContext({
    module: mod,
    exports: mod.exports,
    console,
    Date,
    Math,
    JSON,
    Map,
    Set,
    Array,
    Object,
    String,
    Number,
    Boolean,
    RegExp,
    Error,
    ...extraGlobals,
  });
  vm.runInContext(js, sandbox, { filename: absPath });
  return mod.exports;
}

function writeJson(filename, data) {
  const outPath = path.join(DATA_OUT_DIR, filename);
  fs.writeFileSync(outPath, JSON.stringify(data, null, 2) + '\n', 'utf8');
  return outPath;
}

// ============================================================================
// 1. Export all 14 LYAH chapters -> chapters.json
// ============================================================================
function exportChapters() {
  const chapters = [];
  for (let i = 1; i <= 14; i++) {
    const num = String(i).padStart(2, '0');
    const mod = loadTsDataModule(`src/data/chapters/ch${num}.ts`);
    const ch = mod[`ch${num}`];
    if (!ch || ch.id !== i) {
      throw new Error(`Failed to load chapter ch${num}`);
    }
    chapters.push(ch);
  }
  writeJson('chapters.json', chapters);
  return chapters.length;
}

// ============================================================================
// 2. Export ChapterKnowledge array -> chapter_knowledge.json
// ============================================================================
function exportChapterKnowledge() {
  const mod = loadTsDataModule('src/data/chapterKnowledge.ts');
  const map = mod.CHAPTER_KNOWLEDGE;
  const list = Object.keys(map)
    .map((k) => Number(k))
    .sort((a, b) => a - b)
    .map((id) => {
      const item = structuredClone(map[id]);
      // Cross-link enriched reduction scenarios & typeclasses cleanly
      if (id === 11 && !item.relatedReductionIds.includes('applicative-validation')) {
        item.relatedReductionIds.push('applicative-validation');
      }
      if (id === 13) {
        if (!item.relatedReductionIds.includes('state-monad-threading')) {
          item.relatedReductionIds.push('state-monad-threading');
        }
        if (!item.relatedTypeclassIds.includes('MonadTrans')) {
          item.relatedTypeclassIds.push('MonadTrans');
        }
        if (!item.relatedTypeclassIds.includes('MonadIO')) {
          item.relatedTypeclassIds.push('MonadIO');
        }
      }
      return item;
    });
  writeJson('chapter_knowledge.json', list);
  return list.length;
}

// ============================================================================
// 3. Export + Enrich Reduction Scenarios (6 existing + 2 new = 8) -> reduction_scenarios.json
// ============================================================================
const NEW_REDUCTION_SCENARIOS = [
  {
    id: 'state-monad-threading',
    num: '07',
    title: 'State Monad 状态线程展开',
    shortTitle: 'State 状态线程',
    enTitle: 'State Monad Threading & runState',
    tagline:
      '看似可变的局部状态，本质是纯函数 s -> (a, s) 经由 (>>=) 隐式穿针引线；runState 在最外层一次性传入初始状态触发整条转换链。',
    relatedChapterId: 13,
    relatedChapterLabel: '第 13 章 · 再来看看更多 Monad',
    relatedH99Ids: ['20', '25'],
    variants: [
      {
        id: 'stack-push-pop',
        label: '栈状态穿线 · runState (push 3 >> pop) [1, 2]',
        shortLabel: '栈 push / pop 穿线',
        expression: 'runState (push 3 >> pop) [1, 2]',
        summary:
          '完整展开 State 的 (>>=) 组合子：先将初始栈 [1, 2] 传入 push 3 得到新栈 [3, 1, 2]，再自动将新栈喂给 pop 弹出栈顶 3，全程无任何原地可变写入。',
        ghciCode:
          'let push x s = ((), x:s); pop (x:xs) = (x, xs); bindS m f s = let (a, s1) = m s in f a s1 in bindS (push 3) (\\_ -> pop) [1, 2]',
        ghciLabel: 'State Monad · 栈状态穿线求值',
        relatedChapterId: 13,
        relatedH99Ids: ['20'],
        steps: [
          {
            before: 'runState (',
            redex: 'push 3 >> pop',
            after: ') [1, 2]',
            rule: '语法去糖 Desugar',
            ruleKind: 'desugar',
            explanation:
              '顺序丢弃运算符 (>>) 定义为 m >> n = m >>= \\_ -> n。因为 push 3 只产生占位结果 ()，后续 pop 忽略该值，只关心被更新后的栈状态。',
            heapNote: '定义：push x = State (\\s -> ((), x:s))；pop = State (\\(x:xs) -> (x, xs))',
          },
          {
            before: '',
            redex: 'runState (push 3 >>= \\_ -> pop) [1, 2]',
            after: '',
            rule: '定律展开 State (>>=)',
            ruleKind: 'law',
            explanation:
              '按 State 的 Monad 实例展开：runState (m >>= f) s0 = let (a, s1) = runState m s0 in runState (f a) s1。初始栈 [1, 2] 被送入第一阶段 push 3。',
            heapNote: '状态线 s0 = [1, 2] 进入第一阶段计算',
          },
          {
            before: 'let (a, s1) = ',
            redex: 'runState (push 3) [1, 2]',
            after: ' in runState ((\\_ -> pop) a) s1',
            rule: 'β-代换 Substitution',
            ruleKind: 'beta',
            explanation:
              '拆开 push 3 内部包裹的纯函数 \\s -> ((), 3:s) 并应用到 [1, 2]，生成新元组 ((), [3, 1, 2])。旧列表 [1, 2] 通过不可变结构共享作为新列表尾部。',
            heapNote: '产出：a = ()，新状态 s1 = 3 : [1, 2] = [3, 1, 2]',
          },
          {
            before: 'runState (',
            redex: '(\\_ -> pop) ()',
            after: ') [3, 1, 2]',
            rule: 'β-代换 Substitution',
            ruleKind: 'beta',
            explanation:
              '将 let 绑定的结果 a = () 与新状态 s1 = [3, 1, 2] 代入后续分支。匿名函数 (\\_ -> pop) 丢弃 ()，得到待执行的动作 pop。',
            heapNote: '状态线 s1 = [3, 1, 2] 隐式传递给 pop',
          },
          {
            before: '',
            redex: '(\\(x:xs) -> (x, xs)) [3, 1, 2]',
            after: '',
            rule: '模式匹配 Pattern Match',
            ruleKind: 'pattern',
            explanation:
              'runState 拆开 pop 内部函数并对 [3, 1, 2] 执行列表构造子 (x:xs) 模式匹配：绑定栈顶 x = 3，剩余栈 xs = [1, 2]。',
            heapNote: '匹配成功：x ↦ 3，xs ↦ [1, 2]（共享原链表尾节点）',
          },
          {
            before: '',
            redex: '(3, [1, 2])',
            after: '',
            rule: '归约完成 Normal Form',
            ruleKind: 'share',
            explanation:
              '得到最终二元组 (3, [1, 2])：左分量是弹出值 3，右分量是最终栈状态 [1, 2]。整条链完全由纯函数组合而成，无任何副作用或可变内存。',
            heapNote: '最终范式：(返回值 3, 终态 [1, 2])',
          },
        ],
      },
      {
        id: 'modify-gets-counter',
        label: '状态修改与投影 · runState (modify (*2) >> gets (+1)) 5',
        shortLabel: 'modify / gets 计数器',
        expression: 'runState (modify (*2) >> gets (+1)) 5',
        summary:
          '演示 mtl 风格最常用的两个基础组合子：modify f 原地变换状态而不产出有意义的值，gets g 读取当前状态并做纯投影而不改变状态。',
        ghciCode:
          'let modifyS f s = ((), f s); getsS g s = (g s, s); bindS m f s = let (a, s1) = m s in f a s1 in bindS (modifyS (*2)) (\\_ -> getsS (+1)) 5',
        ghciLabel: 'State Monad · modify 与 gets 组合',
        relatedChapterId: 13,
        relatedH99Ids: ['25'],
        steps: [
          {
            before: 'runState (',
            redex: 'modify (*2) >> gets (+1)',
            after: ') 5',
            rule: '语法去糖 Desugar',
            ruleKind: 'desugar',
            explanation:
              '先将 (>>) 去糖为 modify (*2) >>= \\_ -> gets (+1)。注意 modify f = State (\\s -> ((), f s))，gets g = State (\\s -> (g s, s))。',
            heapNote: '构造纯状态转换描述，初始状态 5 尚未注入',
          },
          {
            before: 'let (_, s1) = ',
            redex: '(\\s -> ((), s * 2)) 5',
            after: ' in runState (gets (+1)) s1',
            rule: 'β-代换 Substitution',
            ruleKind: 'beta',
            explanation:
              'runState 注入初始状态 s0 = 5，触发第一阶段 modify (*2) 的状态函数。此时 s * 2 在惰性状态下形成 Thunk，等待后续消费或强制求值。',
            heapNote: '堆绑定：s1 ↦ THUNK(5 * 2)',
          },
          {
            before: 'let (_, s1) = ((), ',
            redex: '5 * 2',
            after: ') in runState (gets (+1)) s1',
            rule: 'WHNF 强制求值',
            ruleKind: 'whnf',
            explanation:
              '乘法归约 5 * 2 ⇒ 10（WHNF）。第一阶段完成，得到状态对 ((), 10)，新状态 s1 = 10 被穿线传递给第二阶段。',
            heapNote: '状态演进：s0 = 5 → s1 = 10',
          },
          {
            before: '',
            redex: 'runState (gets (+1)) 10',
            after: '',
            rule: 'β-代换 Substitution',
            ruleKind: 'beta',
            explanation:
              '展开 gets (+1) = State (\\s -> (s + 1, s)) 并传入状态 10。gets 的语义关键是：只对返回值应用 (+1)，而状态槽位原样保留 10。',
            heapNote: '形成表达式：(10 + 1, 10)',
          },
          {
            before: '(',
            redex: '10 + 1',
            after: ', 10)',
            rule: 'WHNF 强制求值',
            ruleKind: 'whnf',
            explanation:
              '对返回值槽位中的算术 redex 10 + 1 强制求值，得到 11；右侧状态槽位保持 10 不变。',
            heapNote: '投影计算：10 + 1 ⇒ 11 · 状态保持 10',
          },
          {
            before: '',
            redex: '(11, 10)',
            after: '',
            rule: '归约完成 Normal Form',
            ruleKind: 'share',
            explanation:
              '最终结果为 (11, 10)：返回值 11 反映了经过 (+1) 投影的结果，而持久状态停留在 modify (*2) 后的 10。',
            heapNote: '最终范式：(返回值 11, 终态 10)',
          },
        ],
      },
    ],
  },
  {
    id: 'applicative-validation',
    num: '08',
    title: 'Applicative 并行校验 vs Monad 短路',
    shortTitle: 'Applicative 并行校验',
    enTitle: 'Applicative Validation vs Monadic Short-Circuit',
    tagline:
      'Monad (>>=) 因后续步骤依赖前值而必然在首个错误处短路；Applicative (<*>) 各分支彼此独立，配合 Semigroup 可一次性收集全部表单校验错误。',
    relatedChapterId: 11,
    relatedChapterLabel: '第 11 章 · Functors、Applicative Functors 与 Monoids',
    relatedH99Ids: ['14', '16'],
    variants: [
      {
        id: 'either-short-circuit',
        label: 'Monad 短路 · Either 链遇错即停',
        shortLabel: 'Either Monad 短路',
        expression: 'Left ["邮箱无效"] >>= \\e -> Left ["密码过短"] >>= \\p -> Right (e, p)',
        summary:
          '当用 Either Monad 串联多个字段校验时，第一项返回 Left 后 (>>=) 立刻短路，第二个校验动作根本没有机会运行，用户一次只能看到第一条错误。',
        ghciCode: 'Left ["邮箱无效"] >>= (\\e -> Left ["密码过短"] >>= (\\p -> Right (e, p)))',
        ghciLabel: 'Either Monad · 首个 Left 即短路',
        relatedChapterId: 11,
        relatedH99Ids: ['14'],
        steps: [
          {
            before: '',
            redex: 'Left ["邮箱无效"] >>= (\\e -> ...)',
            after: '',
            rule: '模式匹配 Either (>>=)',
            ruleKind: 'pattern',
            explanation:
              '查阅 Either 的 Monad 实例：Left err >>= _ = Left err；Right x >>= f = f x。此处左操作数外层构造子匹配 Left ["邮箱无效"]。',
            heapNote: '待匹配构造子：Left ["邮箱无效"]',
          },
          {
            before: '',
            redex: 'Left err >>= _',
            after: '  ⇒  Left err',
            rule: '短路求值 Short-Circuit',
            ruleKind: 'shortcircuit',
            explanation:
              '因为右支回调 (\\e -> ...) 依赖左支解包出的值 e，在缺乏有效 e 的情况下无法调用后续函数，Either Monad 只能立即放弃右侧整棵子树。',
            heapNote: '右侧密码校验 Thunk 从未进入求值，直接被丢弃',
          },
          {
            before: '丢弃未求值分支：',
            redex: 'Left ["密码过短"]',
            after: ' 永远不会执行',
            rule: 'Thunk 延迟',
            ruleKind: 'thunk',
            explanation:
              '这是 Monad 顺序依赖的固有代价：由于 (>>=) 允许后一步根据前一步的值动态改变控制流，类型系统无法在不拿到 e 的前提下安全执行后续校验。',
            heapNote: '密码校验错误被静默掩盖，用户需二次提交才能发现',
          },
          {
            before: '直接返回首个错误：',
            redex: 'Left ["邮箱无效"]',
            after: '',
            rule: 'WHNF 强制求值',
            ruleKind: 'whnf',
            explanation:
              '表达式已经到达外层构造子 Left 的弱头范式，无需触碰任何剩余绑定，直接向上层调用者传播错误。',
            heapNote: '短路路径：总归约步数 O(1)',
          },
          {
            before: '',
            redex: 'Left ["邮箱无效"]',
            after: '',
            rule: '归约完成 Normal Form',
            ruleKind: 'share',
            explanation:
              '最终只捕获了 ["邮箱无效"]。如果业务需要“依赖前一步结果的顺序流程”（如查库后再发邮件），短路是优点；但对表单独立字段校验则是体验缺陷。',
            heapNote: '最终范式：Left ["邮箱无效"]（仅 1 条错误）',
          },
        ],
      },
      {
        id: 'validation-accumulate',
        label: 'Applicative 聚合 · Validation 错误累积',
        shortLabel: 'Validation 错误聚合',
        expression: '(,) <$> Failure ["邮箱无效"] <*> Failure ["密码过短"]',
        summary:
          '借助同构于 Either 但专为 Applicative 设计的 Validation e a，(<*>) 在左右皆为 Failure 时利用 Semigroup (<>) 合并全部错误，展示 Applicative 相比 Monad 的静态并行优势。',
        ghciCode:
          'data Validation e a = Failure e | Success a\nlet vAp (Failure e1) (Failure e2) = Failure (e1 ++ e2); vAp (Failure e) _ = Failure e; vAp _ (Failure e) = Failure e; vAp (Success f) (Success x) = Success (f x) in vAp (Failure ["邮箱无效"]) (Failure ["密码过短"])',
        ghciLabel: 'Applicative Validation · 错误累加',
        relatedChapterId: 11,
        relatedH99Ids: ['16'],
        steps: [
          {
            before: '(',
            redex: '(,) <$> Failure ["邮箱无效"]',
            after: ') <*> Failure ["密码过短"]',
            rule: '左结合分组',
            ruleKind: 'desugar',
            explanation:
              '(<$>) 与 (<*>) 均为 infixl 4（同优先级左结合），表达式先对左侧执行 Functor 映射 fmap (,) (Failure ["邮箱无效"])。',
            heapNote: '结构独立：左右两个表单字段校验互不依赖对方的值',
          },
          {
            before: '',
            redex: 'fmap (,) (Failure ["邮箱无效"])',
            after: ' <*> Failure ["密码过短"]',
            rule: '模式匹配 Functor',
            ruleKind: 'pattern',
            explanation:
              '按 Validation 的 Functor 实例：fmap _ (Failure e) = Failure e。因为没有成功值可包装，直接原样保留 Failure ["邮箱无效"]。',
            heapNote: '左侧归约为 Failure ["邮箱无效"] :: Validation [String] (b -> (a, b))',
          },
          {
            before: '',
            redex: 'Failure ["邮箱无效"] <*> Failure ["密码过短"]',
            after: '',
            rule: '模式匹配 Applicative (<*>)',
            ruleKind: 'pattern',
            explanation:
              '关键分水岭！与 Either 的 (<*>) 必须与 (>>=) 保持一致从而短路不同，Validation 不提供 Monad 实例，其 (<*>) 专门检查两端是否同为 Failure。',
            heapNote: '进入分支：Semigroup e => Failure e1 <*> Failure e2 = Failure (e1 <> e2)',
          },
          {
            before: 'Failure (',
            redex: '["邮箱无效"] <> ["密码过短"]',
            after: ')',
            rule: '定律展开 Semigroup (<>)',
            ruleKind: 'law',
            explanation:
              '调用错误容器 [String] 的 Semigroup 实例（列表拼接 ++），将两个独立校验失败原因无损合并为一个完整错误列表。',
            heapNote: '合并运算：["邮箱无效"] ++ ["密码过短"]',
          },
          {
            before: 'Failure ',
            redex: '["邮箱无效", "密码过短"]',
            after: '',
            rule: 'WHNF 强制求值',
            ruleKind: 'whnf',
            explanation:
              '列表拼接完成，构造出聚合后的 Failure 节点。注意正因为 Validation 故意拒绝实现 Monad，它才合法地打破了短路限制。',
            heapNote: '聚合错误数：2 条 · 零信息丢失',
          },
          {
            before: '',
            redex: 'Failure ["邮箱无效", "密码过短"]',
            after: '',
            rule: '归约完成 Normal Form',
            ruleKind: 'share',
            explanation:
              '一次校验收集全部字段错误！这是 Haskell 中“最少权力原则（Principle of Least Power）”的经典范例：只需要独立组合时选 Applicative 而非 Monad。',
            heapNote: '最终范式：Failure ["邮箱无效", "密码过短"]',
          },
        ],
      },
    ],
  },
];

function exportReductionScenarios() {
  const mod = loadTsDataModule('src/data/reductionScenarios.ts', {
    ref: (v) => ({ value: v }),
  });
  const baseScenarios = structuredClone(mod.REDUCTION_SCENARIOS);
  const allScenarios = [...baseScenarios, ...NEW_REDUCTION_SCENARIOS];
  writeJson('reduction_scenarios.json', allScenarios);
  return allScenarios.length;
}

// ============================================================================
// 4. Export + Enrich Typeclass Graph (14 -> 17 nodes, 8 -> 11 typedHoles) -> typeclass_graph.json
// ============================================================================
const NEW_TYPECLASS_NODES = [
  {
    id: 'MonadIO',
    cluster: 'container-effect',
    x: 278,
    y: 456,
    kind: '(* -> *) -> Constraint',
    kindShort: '* -> *',
    module: 'Control.Monad.IO.Class (base)',
    hackageUrl: 'https://hackage.haskell.org/package/base/docs/Control-Monad-IO-Class.html',
    chapterId: 13,
    chapterLabel: '第 13 章 · 再来看看更多 Monad',
    superclasses: ['Monad'],
    subclasses: [],
    companions: ['MonadTrans'],
    intuition:
      '允许任意以 IO 为底层的 Monad（或 Transformer 栈）通过 liftIO 直接嵌入真实 IO 动作，而无需手写一连串嵌套的 lift . lift。',
    minimalDefinition: '{-# MINIMAL liftIO #-}',
    coreSignature: `class Monad m => MonadIO m where
  liftIO :: IO a -> m a`,
    laws: [
      {
        name: '保持单位元 (Identity)',
        equation: 'liftIO . return == return',
        explanation: '把纯值先包进 IO 再提升到 m，等价于直接用 m 的 return/pure 包装，不得引入额外副作用。',
      },
      {
        name: '保持绑定组合 (Composition)',
        equation: 'liftIO (m >>= f) == liftIO m >>= (liftIO . f)',
        explanation: 'liftIO 必须是一个 Monad 同态（Monad Morphism），先在 IO 内部顺序组合再提升，等价于分别提升后再在 m 中组合。',
      },
    ],
    instances: [
      {
        typeName: 'IO',
        behavior: '基础平凡实例：liftIO = id，零成本直通。',
        example: 'liftIO (putStrLn "hi") :: IO ()',
      },
      {
        typeName: 'ReaderT r m / StateT s m',
        behavior: '只要内层 m 满足 MonadIO m，自动递归定义为 liftIO = lift . liftIO，贯穿任意深度栈层。',
        example: 'runReaderT (liftIO getLine) config',
      },
      {
        typeName: 'ExceptT e m',
        behavior: '将底层 IO 动作提升进可失败的计算栈中，默认包装为 Right 结果继续传递。',
        example: 'runExceptT (liftIO (pure 42) :: ExceptT String IO Int)',
      },
    ],
    ghciExample: ':t liftIO',
  },
  {
    id: 'MonadTrans',
    cluster: 'container-effect',
    x: 452,
    y: 456,
    kind: '((* -> *) -> * -> *) -> Constraint',
    kindShort: '(* -> *) -> * -> *',
    module: 'Control.Monad.Trans.Class (transformers)',
    hackageUrl: 'https://hackage.haskell.org/package/transformers/docs/Control-Monad-Trans-Class.html',
    chapterId: 13,
    chapterLabel: '第 13 章 · 再来看看更多 Monad',
    superclasses: [],
    subclasses: [],
    companions: ['Monad', 'MonadIO'],
    intuition:
      'Monad 变换器的统一提升接口：给定一层新的效应外壳 t（如 StateT、ReaderT、ExceptT），lift 负责把内层 Monad m 的计算无缝提升到组合栈 t m 中。',
    minimalDefinition: '{-# MINIMAL lift #-}',
    coreSignature: `class MonadTrans t where
  lift :: Monad m => m a -> t m a`,
    laws: [
      {
        name: '保持纯值提升 (Identity)',
        equation: 'lift . return == return',
        explanation: '将内层单子的纯返回动作提升到外层变换器中，必须等价于外层自身的 return，不触发外层额外状态或失败分支。',
      },
      {
        name: '保持顺序组合 (Composition)',
        equation: 'lift (m >>= f) == lift m >>= (lift . f)',
        explanation: 'lift 必须严格保持内层 Monad 的绑定结构，保证在组合栈中重构代码块不改变语义。',
      },
    ],
    instances: [
      {
        typeName: 'ReaderT r',
        behavior: '忽略只读环境参数 r，直接执行内层 m a：lift m = ReaderT (\\_ -> m)。',
        example: 'lift (Just 42) :: ReaderT Env Maybe Int',
      },
      {
        typeName: 'StateT s',
        behavior: '原样透传当前状态 s，把内层结果 a 打包为 (a, s)：lift m = StateT (\\s -> fmap (\\a -> (a, s)) m)。',
        example: 'lift (Right 1) :: StateT Int (Either String) Int',
      },
      {
        typeName: 'ExceptT e / MaybeT',
        behavior: '将内层动作的结果包裹为 Right 或 Just，表示该内层步骤本身未触发外层异常。',
        example: 'lift [1, 2] :: MaybeT [] Int',
      },
    ],
    ghciExample: ':k MonadTrans',
  },
  {
    id: 'Profunctor',
    cluster: 'generalised-morphism',
    x: 696,
    y: 456,
    kind: '(* -> * -> *) -> Constraint',
    kindShort: '* -> * -> *',
    module: 'Data.Profunctor (profunctors)',
    hackageUrl: 'https://hackage.haskell.org/package/profunctors/docs/Data-Profunctor.html',
    chapterId: 13,
    chapterLabel: '第 13 章 · 再来看看更多 Monad',
    superclasses: [],
    subclasses: [],
    companions: ['Bifunctor', 'Arrow', 'Category'],
    intuition:
      '抽象“带输入端口与输出端口的转换器 p a b”：第一类型参数 a 逆变（lmap 预处理输入），第二类型参数 b 协变（rmap 后处理输出），是函数 (->)、Arrow 与现代 Optics/Lens 的统一数学基石。',
    minimalDefinition: '{-# MINIMAL dimap | (lmap, rmap) #-}',
    coreSignature: `class Profunctor p where
  dimap :: (a -> b) -> (c -> d) -> p b c -> p a d
  lmap  :: (a -> b) -> p b c -> p a c
  rmap  :: (b -> c) -> p a b -> p a c`,
    laws: [
      {
        name: '双端恒等律 (Identity)',
        equation: 'dimap id id == id',
        explanation: '不对输入做预处理、也不对输出做后处理时，原转换器保持完全不变。',
      },
      {
        name: '逆协变组合律 (Composition)',
        equation: 'dimap (f . g) (h . i) == dimap g h . dimap f i',
        explanation: '注意输入端（逆变）函数复合顺序反转、输出端（协变）函数复合顺序保持，这是逆变函子与协变函子结合的核心特征。',
      },
    ],
    instances: [
      {
        typeName: '(->) (纯函数)',
        behavior: '最直观的 Profunctor：dimap pre post f = post . f . pre，先用 pre 适配输入，再跑 f，最后用 post 适配输出。',
        example: 'let dimapF pre post f = post . f . pre in dimapF length (*2) (+1) "abc"  -- 8',
      },
      {
        typeName: 'Kleisli m',
        behavior: '包裹效应函数 a -> m b；lmap 预处理输入 a，rmap 通过 fmap 后处理输出 b。',
        example: 'dimap read show (Kleisli safeSqrt)',
      },
      {
        typeName: 'Star f / Forget r',
        behavior: '现代 Profunctor Optics 库（如 optics / lens）用不同 Profunctor 实例统一编码 Lens、Prism、Traversal 与 Getter。',
      },
    ],
    ghciExample: 'let dimapFn pre post f = post . f . pre in dimapFn length (*2) (+1) "haskell"',
  },
];

const NEW_TYPECLASS_EDGES = [
  {
    id: 'monad-monadio',
    from: 'Monad',
    to: 'MonadIO',
    relation: 'superclass',
    path: 'M 278 388 L 278 434',
  },
  {
    id: 'monad-monadtrans',
    from: 'Monad',
    to: 'MonadTrans',
    relation: 'conceptual',
    label: 'lift',
    path: 'M 318 388 Q 366 412, 412 434',
    labelPos: { x: 374, y: 406 },
  },
  {
    id: 'monadtrans-monadio',
    from: 'MonadTrans',
    to: 'MonadIO',
    relation: 'conceptual',
    label: 'liftIO',
    path: 'M 397 456 L 333 456',
    labelPos: { x: 365, y: 448 },
  },
  {
    id: 'profunctor-arrow',
    from: 'Profunctor',
    to: 'Arrow',
    relation: 'conceptual',
    label: 'Strong',
    path: 'M 726 434 C 746 416, 764 402, 772 378',
    labelPos: { x: 766, y: 412 },
  },
];

const NEW_TYPED_HOLES = [
  {
    id: 'hole-traverse-maybe',
    title: 'Traversable 效应翻转空洞',
    conceptTag: 'Traversable · traverse',
    relatedTypeclass: 'Traversable',
    exprBefore: 'traverse ',
    exprAfter: ' [Just 1, Just 2] :: Maybe [Int]',
    holeDisplay: '_',
    fullTemplate: 'traverse _ [Just 1, Just 2] :: Maybe [Int]',
    inferredHoleType: 'Maybe Int -> Maybe Int',
    ghcHoleDiagnostic: `• Found hole: _ :: Maybe Int -> Maybe Int
• In the first argument of ‘traverse’, namely ‘_’
  In the expression: traverse _ [Just (1 :: Int), Just 2] :: Maybe [Int]`,
    unificationSteps: [
      {
        step: 1,
        source: 'traverse',
        constraint: '(Traversable t, Applicative f) => (a -> f b) -> t a -> f (t b)',
        detail: 'traverse 用带效应的函数 (a -> f b) 遍历容器 t a，并将内外两层容器翻转为 f (t b)。',
      },
      {
        step: 2,
        source: '[Just 1, Just 2]',
        constraint: 't ~ [],  a ~ Maybe Int',
        detail: '输入是元素类型为 Maybe Int 的列表，因此外层可遍历容器 t 统一为 []，元素类型 a 统一为 Maybe Int。',
      },
      {
        step: 3,
        source: ':: Maybe [Int]',
        constraint: 'f (t b) ~ Maybe [Int]  ⇒  f ~ Maybe,  b ~ Int',
        detail: '结果标注将效应层 f 统一为 Maybe，将内部元素类型 b 统一为 Int。',
      },
      {
        step: 4,
        source: '合并解',
        constraint: '_ :: Maybe Int -> Maybe Int',
        detail: '把 a ~ Maybe Int、f ~ Maybe、b ~ Int 代回 (a -> f b)，推出空洞类型为 Maybe Int -> Maybe Int！',
      },
    ],
    candidates: [
      {
        id: 'traverse-id',
        code: 'id',
        typeSignature: 'a -> a  (特化为 Maybe Int -> Maybe Int)',
        isValid: true,
        evalResult: 'Just [1,2]',
        explanation: '填入 id 正是标准库中 sequenceA = traverse id 的精确定义！它将 [Maybe Int] 翻转为 Maybe [Int]，任一项为 Nothing 则整体短路为 Nothing。',
        ghciCode: 'let traverseM f = foldr (\\x acc -> (:) <$> f x <*> acc) (Just []) in traverseM id [Just 1, Just 2]',
      },
      {
        id: 'traverse-fmap-ten',
        code: '(fmap (* 10))',
        typeSignature: 'Functor f => f Int -> f Int',
        isValid: true,
        evalResult: 'Just [10,20]',
        explanation: 'fmap (* 10) 在 f ~ Maybe 时实例化为 Maybe Int -> Maybe Int，边遍历翻转容器边把每个数值乘以 10。',
        ghciCode: 'let traverseM f = foldr (\\x acc -> (:) <$> f x <*> acc) (Just []) in traverseM (fmap (* 10)) [Just 1, Just 2]',
      },
      {
        id: 'traverse-mul2-wrong',
        code: '(* 2)',
        typeSignature: 'Num a => a -> a',
        isValid: false,
        ghcError: `No instance for (Num (Maybe Int)) arising from a use of ‘*’
  Expected: Maybe Int -> Maybe Int
    Actual: Int -> Int`,
        explanation: '(* 2) 只能作用于裸数字 Int，不能直接作用于 Maybe Int；必须用 fmap (* 2) 提升进 Maybe 上下文。',
        ghciCode: ':t (* 2)',
      },
    ],
    defaultGhciTypeQuery: ':k Traversable',
  },
  {
    id: 'hole-foldr-cons',
    title: 'foldr 列表重构与变形空洞',
    conceptTag: 'Foldable · foldr 构造子替换',
    relatedTypeclass: 'Foldable',
    exprBefore: 'foldr ',
    exprAfter: ' [] [1, 2, 3] :: [Int]',
    holeDisplay: '_',
    fullTemplate: 'foldr _ [] [1, 2, 3] :: [Int]',
    inferredHoleType: 'Int -> [Int] -> [Int]',
    ghcHoleDiagnostic: `• Found hole: _ :: Int -> [Int] -> [Int]
• In the first argument of ‘foldr’, namely ‘_’
  In the expression: foldr _ [] ([1, 2, 3] :: [Int]) :: [Int]`,
    unificationSteps: [
      {
        step: 1,
        source: 'foldr',
        constraint: 'Foldable t => (a -> b -> b) -> b -> t a -> b',
        detail: 'foldr 的本质是把列表里的每个 (:) 替换成步进函数 f，把末尾 [] 替换成初始值 z。',
      },
      {
        step: 2,
        source: '[] 与 :: [Int]',
        constraint: 'b ~ [Int]',
        detail: '初始累加器为 []，最终结果标注为 [Int]，直接将结果类型变量 b 锁定为 [Int]。',
      },
      {
        step: 3,
        source: '[1, 2, 3]',
        constraint: 't ~ [],  a ~ Int',
        detail: '输入列表给出容器 t ~ [] 以及当前元素类型 a ~ Int。',
      },
      {
        step: 4,
        source: '合并解',
        constraint: '_ :: Int -> [Int] -> [Int]',
        detail: '代入 (a -> b -> b)，空洞接收当前元素 Int 与右侧已构建好的子列表 [Int]，返回新列表 [Int]。',
      },
    ],
    candidates: [
      {
        id: 'foldr-cons-op',
        code: '(:)',
        typeSignature: 'a -> [a] -> [a]',
        isValid: true,
        evalResult: '[1,2,3]',
        explanation: '把 (:) 换回 (:)、[] 换回 []，得到恒等重构 foldr (:) [] xs == xs —— 这是理解右折叠最深刻的代数恒等式。',
        ghciCode: 'foldr (:) [] ([1, 2, 3] :: [Int])',
      },
      {
        id: 'foldr-map-double',
        code: '(\\x acc -> x * 2 : acc)',
        typeSignature: 'Int -> [Int] -> [Int]',
        isValid: true,
        evalResult: '[2,4,6]',
        explanation: '展示如何用 foldr 实现 map (*2)：把每个元素翻倍后再压入右侧结果列表头部。',
        ghciCode: 'foldr (\\x acc -> x * 2 : acc) [] ([1, 2, 3] :: [Int])',
      },
      {
        id: 'foldr-filter-odd',
        code: '(\\x acc -> if odd x then x : acc else acc)',
        typeSignature: 'Int -> [Int] -> [Int]',
        isValid: true,
        evalResult: '[1,3]',
        explanation: '展示如何用 foldr 实现 filter odd：满足条件才保留元素，否则原样返回右侧累加列表 acc。',
        ghciCode: 'foldr (\\x acc -> if odd x then x : acc else acc) [] ([1, 2, 3] :: [Int])',
      },
      {
        id: 'foldr-plus-wrong',
        code: '(+)',
        typeSignature: 'Num a => a -> a -> a',
        isValid: false,
        ghcError: `Couldn't match expected type ‘[Int]’ with actual type ‘Int’
  Expected: Int -> [Int] -> [Int]
    Actual: Int -> Int -> Int`,
        explanation: '(+) 要求两个参数和返回值是同一种数值类型，无法把 Int 直接加到列表 [Int] 上。',
        ghciCode: ':t (+)',
      },
    ],
    defaultGhciTypeQuery: ':t foldr (:) [] ([1, 2, 3] :: [Int])',
  },
  {
    id: 'hole-lifta2-maybe',
    title: 'liftA2 语义融合提升空洞',
    conceptTag: 'Applicative · liftA2',
    relatedTypeclass: 'Applicative',
    exprBefore: 'liftA2 ',
    exprAfter: ' (Just 3) (Just 4) :: Maybe Int',
    holeDisplay: '_',
    fullTemplate: 'liftA2 _ (Just 3) (Just 4) :: Maybe Int',
    inferredHoleType: 'Int -> Int -> Int',
    ghcHoleDiagnostic: `• Found hole: _ :: Int -> Int -> Int
• In the first argument of ‘liftA2’, namely ‘_’
  In the expression: liftA2 _ (Just (3 :: Int)) (Just 4) :: Maybe Int`,
    unificationSteps: [
      {
        step: 1,
        source: 'liftA2',
        constraint: 'Applicative f => (a -> b -> c) -> f a -> f b -> f c',
        detail: '自 GHC 9.6 (base 4.18) 起 liftA2 已进入 Prelude 并成为 Applicative 的核心方法之一，可直接将二元纯函数提升至任意 Applicative。',
      },
      {
        step: 2,
        source: '(Just 3) 与 (Just 4)',
        constraint: 'f ~ Maybe,  a ~ Int,  b ~ Int',
        detail: '两个上下文参数共享容器构造子 f ~ Maybe，并分别携带数值参数 a ~ Int 与 b ~ Int。',
      },
      {
        step: 3,
        source: ':: Maybe Int',
        constraint: 'f c ~ Maybe Int  ⇒  c ~ Int',
        detail: '返回值标注 Maybe Int 与 f c 统一，解出最终输出类型 c ~ Int。',
      },
      {
        step: 4,
        source: '合并解',
        constraint: '_ :: Int -> Int -> Int',
        detail: '代入 (a -> b -> c) 得到 _ :: Int -> Int -> Int。对比 f <$> x <*> y，liftA2 在某些容器上还可避免构造中间函数闭包，性能更佳。',
      },
    ],
    candidates: [
      {
        id: 'lifta2-add',
        code: '(+)',
        typeSignature: 'Num a => a -> a -> a',
        isValid: true,
        evalResult: 'Just 7',
        explanation: 'liftA2 (+) (Just 3) (Just 4) 等价于 (+) <$> Just 3 <*> Just 4，但无需手动串联两个中缀运算符。',
        ghciCode: 'liftA2 (+) (Just 3) (Just 4)',
      },
      {
        id: 'lifta2-combine',
        code: '(\\x y -> x * 10 + y)',
        typeSignature: 'Int -> Int -> Int',
        isValid: true,
        evalResult: 'Just 34',
        explanation: '自定义二元纯函数将十位 3 与个位 4 拼合成 34，自动继承 Maybe 的 Nothing 传播行为。',
        ghciCode: 'liftA2 (\\x y -> x * 10 + y) (Just 3) (Just 4)',
      },
      {
        id: 'lifta2-sub',
        code: '(-)',
        typeSignature: 'Num a => a -> a -> a',
        isValid: true,
        evalResult: 'Just (-1)',
        explanation: '(-) 严格保持参数顺序：第一个参数 3 减去第二个参数 4 得到 Just (-1)。',
        ghciCode: 'liftA2 (-) (Just 3) (Just 4)',
      },
      {
        id: 'lifta2-show-wrong',
        code: 'show',
        typeSignature: 'Show a => a -> String',
        isValid: false,
        ghcError: `Couldn't match expected type ‘Int -> Int’
            with actual type ‘[Char]’
  Expected: Int -> Int -> Int
    Actual: Int -> String`,
        explanation: 'show 只接收 1 个参数且返回 String，既不满足二元函数元数要求，也不满足结果类型 Int。',
        ghciCode: ':t show',
      },
    ],
    defaultGhciTypeQuery: ':t liftA2 (+)',
  },
];

function exportTypeclassGraph() {
  const mod = loadTsDataModule('src/data/typeclassGraphData.ts');

  // Resize clusters cleanly for 860x520 coordinate space so all 17 nodes have generous breathing room
  const clusters = structuredClone(mod.typeclassClusters).map((c) => {
    if (c.id === 'value-algebra') return { ...c, height: 474 };
    if (c.id === 'container-effect') return { ...c, height: 474 };
    if (c.id === 'generalised-morphism') return { ...c, height: 230 };
    return c;
  });

  // Update Monad's subclasses/companions and Arrow/Bifunctor companions to reflect the 3 new nodes
  const nodes = structuredClone(mod.typeclassNodes).map((n) => {
    if (n.id === 'Monad') {
      return {
        ...n,
        subclasses: [...n.subclasses, 'MonadIO'],
        companions: [...(n.companions || []), 'MonadTrans'],
      };
    }
    if (n.id === 'Arrow') {
      return {
        ...n,
        companions: [...(n.companions || []), 'Profunctor'],
      };
    }
    return n;
  });
  nodes.push(...NEW_TYPECLASS_NODES);

  // Re-route `monad-arrow` cleanly along bottom corridor y=512 (zero crossings with MonadIO & Profunctor)
  const edges = structuredClone(mod.typeclassEdges).map((e) => {
    if (e.id === 'monad-arrow') {
      return {
        ...e,
        path: 'M 240 388 L 240 508 Q 240 514 248 514 L 814 514 Q 822 514 822 506 L 822 378',
        labelPos: { x: 536, y: 508 },
      };
    }
    return e;
  });
  edges.push(...NEW_TYPECLASS_EDGES);

  // Ensure every typedHole has a non-null relatedTypeclass for strict Codable compatibility
  const typedHoles = structuredClone(mod.typedHolePuzzles).map((h) => {
    if (!h.relatedTypeclass) {
      if (h.id === 'hole-zipwith') return { ...h, relatedTypeclass: 'Applicative' };
      if (h.id === 'hole-filter') return { ...h, relatedTypeclass: 'Foldable' };
      return { ...h, relatedTypeclass: 'Functor' };
    }
    return h;
  });
  typedHoles.push(...NEW_TYPED_HOLES);

  writeJson('typeclass_graph.json', { clusters, nodes, edges, typedHoles });
  return {
    clusters: clusters.length,
    nodes: nodes.length,
    edges: edges.length,
    typedHoles: typedHoles.length,
  };
}

// ============================================================================
// 5. Export Hackage Signatures -> hackage_signatures.json
// ============================================================================
function exportHackageSignatures() {
  const mod = loadTsDataModule('src/data/hackageSignatures.ts');
  writeJson('hackage_signatures.json', mod.hackageSignatures);
  return mod.hackageSignatures.length;
}

// ============================================================================
// 6. Copy static JSON datasets & Manim MP4 media files
// ============================================================================
function copyStaticAssets() {
  fs.copyFileSync(
    path.join(SOURCE_ROOT, 'public/data/h99-problems.json'),
    path.join(DATA_OUT_DIR, 'h99_problems.json'),
  );
  fs.copyFileSync(
    path.join(SOURCE_ROOT, 'public/data/hackage-index.json'),
    path.join(DATA_OUT_DIR, 'hackage_index.json'),
  );

  const mp4Files = ['fold_reduction.mp4', 'functor_applicative_monad.mp4', 'zipper_navigation.mp4'];
  for (const f of mp4Files) {
    fs.copyFileSync(
      path.join(SOURCE_ROOT, 'public/animations', f),
      path.join(MEDIA_OUT_DIR, f),
    );
  }
  return mp4Files.length;
}

// ============================================================================
// 7. Bundle offline GHCi evaluator for iPadOS JavaScriptCore -> ghci-offline-core.js
// ============================================================================
function bundleGhciOfflineCore() {
  const srcPath = path.join(SOURCE_ROOT, 'src/services/ghciEngine.ts');
  const rawTs = fs.readFileSync(srcPath, 'utf8');
  const lines = rawTs.split('\n');

  // Extract only the pure offline parts:
  // - Type declarations (lines 1..30) — stripped by stripTypeScriptTypes
  // - parseLeadingCommand (lines 115..137)
  // - Tier 3 offline evaluator & HM type inferencer (lines 223..end)
  // This guarantees ZERO references to fetch, AbortController, setTimeout, or DOM APIs!
  const parseCmdStart = lines.findIndex((l) => l.startsWith('function parseLeadingCommand('));
  const evalHaskellStart = lines.findIndex((l) => l.startsWith('/** Main unified entrypoint'));
  const tier3Start = lines.findIndex((l) => l.includes('TIER 3: BUILT-IN ZERO-DEPENDENCY'));

  if (parseCmdStart < 0 || evalHaskellStart < 0 || tier3Start < 0) {
    throw new Error('Could not locate offline evaluator boundaries in ghciEngine.ts');
  }

  const offlineTs = [
    ...lines.slice(0, 31),
    ...lines.slice(parseCmdStart, evalHaskellStart),
    ...lines.slice(tier3Start),
  ].join('\n');

  let strippedJs = stripTypeScriptTypes(offlineTs, { mode: 'transform' });
  // Remove remaining `export` keywords from function/const declarations inside the IIFE
  strippedJs = strippedJs.replace(/^export\s+(?=(?:async\s+)?function|const|let|var)/gm, '');

  const bundle = `/* eslint-disable */
/**
 * Self-contained Offline Haskell Evaluator & Hindley-Milner Type Inferencer
 * Compiled from haskell-learning/src/services/ghciEngine.ts for Apple JavaScriptCore (iPadOS 17+).
 * Zero DOM / fetch / timer dependencies.
 */
(function (root) {
  'use strict';

  // Safe performance.now() shim for JavaScriptCore JSContext (where performance is undefined)
  var performance = (typeof root !== 'undefined' && root && root.performance && typeof root.performance.now === 'function')
    ? root.performance
    : { now: function () { return Date.now(); } };

${strippedJs}

  // Enrich offline GHC 9.x signature/kind/info tables for iPadOS new curriculum nodes
  Object.assign(AUTHORITATIVE_TYPES, {
    lift: '(MonadTrans t, Monad m) => m a -> t m a',
    liftIO: 'MonadIO m => IO a -> m a',
    traverse: '(Traversable t, Applicative f) => (a -> f b) -> t a -> f (t b)',
    sequenceA: '(Traversable t, Applicative f) => t (f a) -> f (t a)',
    dimap: 'Profunctor p => (a -> b) -> (c -> d) -> p b c -> p a d',
    lmap: 'Profunctor p => (a -> b) -> p b c -> p a c',
    rmap: 'Profunctor p => (b -> c) -> p a b -> p a c',
  });
  Object.assign(AUTHORITATIVE_KINDS, {
    MonadTrans: 'MonadTrans :: ((* -> *) -> * -> *) -> Constraint',
    MonadIO: 'MonadIO :: (* -> *) -> Constraint',
    Profunctor: 'Profunctor :: (* -> * -> *) -> Constraint',
  });
  Object.assign(AUTHORITATIVE_INFO, {
    MonadTrans: 'type MonadTrans :: ((* -> *) -> * -> *) -> Constraint\\nclass MonadTrans t where\\n  lift :: Monad m => m a -> t m a\\n  {-# MINIMAL lift #-}\\n  \\t-- Defined in Control.Monad.Trans.Class (transformers)',
    MonadIO: 'type MonadIO :: (* -> *) -> Constraint\\nclass Monad m => MonadIO m where\\n  liftIO :: IO a -> m a\\n  {-# MINIMAL liftIO #-}\\n  \\t-- Defined in Control.Monad.IO.Class (base)',
    Profunctor: 'type Profunctor :: (* -> * -> *) -> Constraint\\nclass Profunctor p where\\n  dimap :: (a -> b) -> (c -> d) -> p b c -> p a d\\n  lmap :: (a -> b) -> p b c -> p a c\\n  rmap :: (b -> c) -> p a b -> p a c\\n  {-# MINIMAL dimap | (lmap, rmap) #-}\\n  \\t-- Defined in Data.Profunctor (profunctors)',
  });

  function safeEvaluate(code, command) {
    var started = performance.now();
    try {
      var cmd = (command === 'eval' || command === 'type' || command === 'info' || command === 'kind')
        ? command
        : undefined;
      var raw = (code === null || code === undefined) ? '' : String(code);
      var res = evaluateOfflineHaskell(raw, cmd);
      return {
        ok: Boolean(res && res.ok),
        stdout: (res && typeof res.stdout === 'string') ? res.stdout : '',
        stderr: (res && typeof res.stderr === 'string') ? res.stderr : '',
        inferredType: (res && typeof res.inferredType === 'string') ? res.inferredType : null,
        engine: 'builtin-offline',
        elapsedMs: (res && typeof res.elapsedMs === 'number') ? res.elapsedMs : Math.round(performance.now() - started),
      };
    } catch (err) {
      return {
        ok: false,
        stdout: '',
        stderr: (err && err.message) ? String(err.message) : String(err),
        inferredType: null,
        engine: 'builtin-offline',
        elapsedMs: Math.round(performance.now() - started),
      };
    }
  }

  function safeEvaluateJSON(code, command) {
    return JSON.stringify(safeEvaluate(code, command));
  }

  function safeReset() {
    try {
      resetOfflineSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  var api = {
    evaluate: safeEvaluate,
    evaluateJSON: safeEvaluateJSON,
    reset: safeReset,
  };

  if (typeof globalThis !== 'undefined') {
    globalThis.HaskellOfflineCore = api;
  }
  if (root && typeof root === 'object') {
    root.HaskellOfflineCore = api;
  }
})(typeof globalThis !== 'undefined' ? globalThis : (typeof self !== 'undefined' ? self : this));
`;

  const outPath = path.join(JS_OUT_DIR, 'ghci-offline-core.js');
  fs.writeFileSync(outPath, bundle, 'utf8');
  return { outPath, bytes: Buffer.byteLength(bundle, 'utf8') };
}

// ============================================================================
// Execute pipeline
// ============================================================================
const chapterCount = exportChapters();
const knowledgeCount = exportChapterKnowledge();
const reductionCount = exportReductionScenarios();
const typeclassStats = exportTypeclassGraph();
const hackageSigCount = exportHackageSignatures();
const mediaCount = copyStaticAssets();
const jsBundleStats = bundleGhciOfflineCore();

console.log(JSON.stringify({
  chapters: chapterCount,
  chapter_knowledge: knowledgeCount,
  reduction_scenarios: reductionCount,
  typeclass_graph: typeclassStats,
  hackage_signatures: hackageSigCount,
  media_mp4_copied: mediaCount,
  ghci_offline_core_bytes: jsBundleStats.bytes,
}, null, 2));
