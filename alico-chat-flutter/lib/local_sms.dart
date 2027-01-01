part of 'local.dart';

class _SmsLogin extends StatefulWidget {
  const _SmsLogin();
  @override
  State<_SmsLogin> createState() => _SmsLoginState();
}

class _SmsLoginState extends State<_SmsLogin> {
  String phone = '', notice = '';
  final code = TextEditingController();
  final cooldowns = <String, int>{};
  bool busy = false;
  int get left => cooldowns[phone] ?? 0;
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    code.dispose();
    super.dispose();
  }

  Future<void> submit(bool send) async {
    if (busy || (send && left > 0)) return;
    if (!RegExp(r'^1[3-9][0-9]{9}$').hasMatch(phone)) {
      setState(() => notice = '请输入正确的大陆手机号');
      return;
    }
    if (!send && code.text.length != 6) {
      setState(() => notice = '请输入6位验证码');
      return;
    }
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final res = await api.post(send ? '/local/sms/send' : '/local/sms/login',
          data: {'phone': phone, if (!send) 'code': code.text});
      if (!mounted) return;
      if (!send) {
        final result = res.data;
        if (result is! RowData || !_validLogin(result)) {
          notice = '登录结果无效，请重新登录';
          return;
        }
        Navigator.pop(context, result);
        return;
      }
      final cooldown = res.data is Map ? res.data['cooldown'] : null;
      if (cooldown is! int || cooldown <= 0) {
        notice = '短信服务未确认发送，请稍后重试';
        return;
      }
      cooldowns[phone] = cooldown;
      notice = '已提交发送，验证码 5 分钟内有效';
      timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() {
          cooldowns.updateAll((_, seconds) => seconds - 1);
          cooldowns.removeWhere((_, seconds) => seconds <= 0);
        });
        if (cooldowns.isEmpty) {
          t.cancel();
          timer = null;
        }
      });
    } on DioException catch (e) {
      if (!mounted) return;
      notice = switch (e.response?.statusCode) {
        503 => '短信服务尚未开通，请联系管理员',
        429 => '请求过于频繁，请稍后再试',
        400 => '验证码错误或已过期',
        502 => '短信服务未确认发送，请稍后重试',
        _ => '请求失败，请检查网络后重试'
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(centerTitle: true, title: const Text('手机号登录')),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(pad, 18, pad, pad), children: [
        const Text('短信验证码登录',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: text)),
        const SizedBox(height: 8),
        const Text('首次验证通过后自动创建账号。重启后需重新验证手机号。', style: sub),
        const SizedBox(height: 24),
        TextField(
            enabled: !busy,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 11,
            decoration:
                const InputDecoration(prefixText: '+86  ', hintText: '手机号'),
            onChanged: (s) {
              if (s == phone) return;
              setState(() {
                phone = s;
                code.clear();
                notice = '';
              });
            }),
        const SizedBox(height: 8),
        TextField(
            enabled: !busy,
            controller: code,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: InputDecoration(
                hintText: '验证码',
                suffixIcon: TextButton(
                    onPressed: busy || left > 0 ? null : () => submit(true),
                    child: Text(left > 0 ? '剩余 $left 秒' : '获取验证码',
                        style: const TextStyle(fontWeight: FontWeight.w600))))),
        if (notice.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(notice, style: sub)
        ],
        const SizedBox(height: 20),
        FilledButton(
            onPressed: busy ? null : () => submit(false),
            child: Text(busy ? '正在处理…' : '登录或注册'))
      ])));
}
