/**
 * ef_json 回归用例(ICNMRP/IAT0XF/IBX583 数字字符串被当日期, IAS4Y2 字符串数组,
 * IC7ITS 换行, IBETJ1 字段顺序, IBOIQT 返回类实例)。结果输出到 hilog(tag: EFVERIFY)
 */
import { JSONObject, JSONArray, JSONUtil } from '@yunkss/eftool';
import { hilog } from '@kit.PerformanceAnalysisKit';

class User {
  name: string = '';
  tags: string[] = [];

  hello(): string {
    return 'hi ' + this.name;
  }
}

export class JsonRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, fn: () => boolean, detail: () => string = () => ''): void {
    let ok = false;
    let extra = '';
    try {
      ok = fn();
      extra = ok ? '' : detail();
    } catch (e) {
      extra = '异常 ' + (e as Error).message;
    }
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${extra.slice(0, 150)}`;
    if (!ok) {
      JsonRegression.failed++;
    }
    JsonRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  static run(): string {
    JsonRegression.lines = [];
    JsonRegression.failed = 0;
    const src = '{"phone":"13800138000","id":"20240101","t":"12:30","n":1,"b":"true","d":"2024-03-01"}';

    let u1: Record<string, Object> = {};
    JsonRegression.check('JSONUtil数字字符串保持字符串', () => {
      u1 = JSONUtil.parseObject<Record<string, Object>>(src);
      return u1['phone'] === '13800138000' && u1['id'] === '20240101' && u1['t'] === '12:30' && u1['b'] === 'true' &&
        u1['n'] === 1 && u1['d'] === '2024-03-01';
    }, () => JSON.stringify(u1));
    let o1: Record<string, Object> = {};
    JsonRegression.check('JSONObject数字字符串不转日期', () => {
      o1 = JSONObject.parseObject<Record<string, Object>>(src);
      return o1['id'] === '20240101' && o1['phone'] === '13800138000' && o1['d'] instanceof Date;
    }, () => JSON.stringify(o1));
    let o2: Record<string, Object> = {};
    JsonRegression.check('字符串数组/单元素数组/对象数组', () => {
      o2 = JSONObject.parseObject<Record<string, Object>>('{"tags":["a","b"],"nums":[1],"objs":[{"x":1}],"one":["1"]}');
      const tags = o2['tags'] as string[];
      const objs = o2['objs'] as Record<string, Object>[];
      return tags.length === 2 && tags[0] === 'a' && (o2['nums'] as number[])[0] === 1 && objs[0]['x'] === 1 &&
        (o2['one'] as string[])[0] === '1';
    }, () => JSON.stringify(o2));
    let u2: Record<string, Object> = {};
    JsonRegression.check('JSONUtil单元素字符串数组', () => {
      u2 = JSONUtil.parseObject<Record<string, Object>>('{"tags":["1"],"list":["a","b"]}');
      return Array.isArray(u2['tags']) && (u2['tags'] as string[])[0] === '1' && (u2['list'] as string[])[1] === 'b';
    }, () => JSON.stringify(u2));
    let pretty = '';
    JsonRegression.check('格式化JSON+字符串内换行', () => {
      const jo = JSONObject.parse('{\n  "a": "line1\nline2",\n  "b": 2\n}');
      pretty = jo.toString();
      return jo.get('a') === 'line1\nline2' && jo.get('b') === 2 && JSON.parse(pretty) !== null;
    }, () => pretty);
    let ordered = '';
    JsonRegression.check('字段顺序保持', () => {
      const obj: Record<string, Object> = { 'z': 1, 'a': 2, 'm': { 'y': 1, 'b': 2 } as Record<string, Object> };
      ordered = JSONObject.toJSONString(obj);
      return ordered === '{"z":1,"a":2,"m":{"y":1,"b":2}}' && JSONObject.parse(ordered).toString() === ordered;
    }, () => ordered);
    let escaped = '';
    JsonRegression.check('字符串转义', () => {
      const obj: Record<string, Object> = { 's': 'he said "hi"\n\\end' };
      escaped = JSONObject.toJSONString(obj);
      return (JSON.parse(escaped) as Record<string, Object>)['s'] === 'he said "hi"\n\\end';
    }, () => escaped);
    let nested = '';
    JsonRegression.check('JSONUtil.toJSONString嵌套不重复序列化', () => {
      const obj: Record<string, Object> = { 'a': { 'b': 1 } as Record<string, Object>, 'n': 2, 'arr': [1, 'x'] };
      nested = JSONUtil.toJSONString(obj);
      return nested === '{"a":{"b":1},"n":2,"arr":[1,"x"]}';
    }, () => nested);
    JsonRegression.check('JSONObject.parseObject返回类实例', () => {
      const user = JSONObject.parseObject<User>('{"name":"csx","tags":["a"]}', true, User);
      return user instanceof User && user.hello() === 'hi csx' && user.tags[0] === 'a';
    });
    JsonRegression.check('JSONUtil.parseArray返回类实例', () => {
      const users = JSONUtil.parseArray<User>('[{"name":"a"},{"name":"b"}]', undefined, User);
      return users.length === 2 && users[1].hello() === 'hi b';
    });
    let arrStr = '';
    JsonRegression.check('JSONArray字符串数组', () => {
      arrStr = JSONArray.parse('["a","b\\"c"]').toString();
      const list = JSONArray.parseArray<string>('["a","b"]');
      return arrStr === '["a","b\\"c"]' && list.length === 2 && list[1] === 'b';
    }, () => arrStr);
    JsonRegression.check('JSONObject.remove后顺序', () => {
      const jo = JSONObject.parse('{"a":1,"b":2,"c":3}');
      jo.remove('b');
      jo.set('d', 4);
      return jo.toString() === '{"a":1,"c":3,"d":4}' && jo.length === 3;
    });

    const summary = `json回归 ${JsonRegression.lines.length - JsonRegression.failed}/${JsonRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + JsonRegression.lines.join('\n');
  }
}
