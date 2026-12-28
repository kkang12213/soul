part of 'local.dart';

class _SmsLogin extends StatefulWidget {
  const _SmsLogin();
  @override
  State<_SmsLogin> createState() => _SmsLoginState();
}

class _SmsLoginState extends State<_SmsLogin> {
  String phone = '', code = '', notice = '';
  bool busy = false;
  int left = 0;
  Timer? timer;
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> submit(bool send) async {
    if (busy) return;
    if (!RegExp(r'^1[3-9][0-9]{9}$').hasMatch(phone)) {
      setState(() => notice = '请输入正确的大陆手机号');
      return;
    }
    if (!send && code.length != 6) {
      setState(() => notice = '请输入6位验证码');
      return;
    }
    setState(() {
      busy = true;
      notice = '';
    });
    try {
      final res = await api.post(send ? '/local/sms/send' : '/local/sms/login',
          data: {'phone': phone, if (!send) 'code': code});
      if (!mounted) return;
      if (!send) {
        Navigator.pop(context, res.data as RowData);
        return;
      }
      left = 60;
      notice = '已提交发送，验证码 5 分钟内有效';
      timer?.cancel();
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => left--);
        if (left == 0) t.cancel();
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
      appBar: AppBar(title: const Text('手机号登录')),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(pad), children: [
        const Text('短信验证码登录', style: heading),
        const SizedBox(height: gap),
        const Text('首次验证通过后自动创建账号。本地测试版重启后返回演示账号。', style: sub),
        const SizedBox(height: pad),
        TextField(
            enabled: !busy,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 11,
            decoration:
                const InputDecoration(prefixText: '+86  ', labelText: '手机号'),
            onChanged: (s) => phone = s),
        TextField(
            enabled: !busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: InputDecoration(
                labelText: '验证码',
                suffixIcon: TextButton(
                    onPressed: busy || left > 0 ? null : () => submit(true),
                    child: Text(left > 0 ? '剩余 $left 秒' : '获取验证码'))),
            onChanged: (s) => code = s),
        if (notice.isNotEmpty) Text(notice, style: sub),
        const SizedBox(height: pad),
        FilledButton(
            onPressed: busy ? null : () => submit(false),
            child: Text(busy ? '正在处理…' : '登录或注册'))
      ])));
}
