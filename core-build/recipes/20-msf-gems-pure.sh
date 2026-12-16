#!/usr/bin/env bash
# Gemas puras (sin extension nativa) del Gemfile.lock de Metasploit
# 6.5.14: 212 de rubygems.org + license_finder (fuente GIT en el lock).
# Descarga .gem oficiales con SHA-256 fijado, verifica que ninguna trae
# extconf.rb (si lo trajera seria nativa y debe ir a 19-msf-gems) y
# empaqueta en tools/msf-gems-pure (componente actualizable separado,
# ver package.sh; instalacion atomica/rollback por el manifiesto).
# Las 11 gemas del lock con extconf que faltaban en 19 (byebug, debug,
# erb, http_parser.rb, nio4r, prism, rbs, ruby-prof, strptime, syslog,
# websocket-driver) se compilan alli como nativas.
source "$(dirname "$0")/../common.sh"

GEMS_DIR="$PREFIX/tools/msf-gems-pure"
HOST_RUBY="$WORK_DIR/host-ruby/bin/ruby"
[ -x "$HOST_RUBY" ] || HOST_RUBY="$(command -v ruby || true)"
[ -n "$HOST_RUBY" ] || { echo "sin ruby del host para gemspecs"; exit 1; }

# nombre version sha256(plataforma ruby, rubygems.org)
GEMS=(
"aarch64 3.0.0 44b6358a7b8d8eb1c00f41f0ce66051e2e611d895ba34f03419fbcb108970625"
"abbrev 0.1.2 ad1b4eaaaed4cb722d5684d63949e4bde1d34f2a95e20db93aecfe7cbac74242"
"actionpack 8.1.4.1 8c6f2e7cbd2653ef0539bde1ff20eb3e2e264e366affe56f0ba7f06d3670cb4b"
"actionview 8.1.4.1 d25b4d9cf8d0c0195ffcfe8b2cf3fcbe6fea54fd7c17f1a9cb8182881463f12b"
"activemodel 8.1.4.1 063caf105372fbc98b2d789e4be23de63ac5c043f7d9330f04e2caddb7012805"
"activerecord 8.1.4.1 bd65599ca0b5d210937f835d42c7aff69d271741c75aab022730be6cbce67e87"
"activesupport 8.1.4.1 16ac4f341ca65c85a1fcdb8ac73f68891aae9e3c4a6f9c3a27daed8b00017ed7"
"addressable 2.10.0 5e13b9c001adf01dd65ad6e0d2a91d2bc07885c0ff2b83f48cbcd95e08d9de62"
"afm 0.2.2 c83e698e759ab0063331ff84ca39c4673b03318f4ddcbe8e90177dd01e4c721a"
"allure-rspec 2.32.0 090b713e641f8f50ca5bc94b5f08d3cee84f1704233f069e22fc1f16fb6e847d"
"allure-ruby-commons 2.32.0 a723d5d41191fee5406ebe9c80c24a308007c8322efbbca51d38c5501b516aa2"
"arel-helpers 2.17.0 0af23b8d32c3ef670eda04e6e371ab177ed684f0edaa06aeed57f822bc0acf6d"
"Ascii85 2.0.1 15cb5d941808543cbb9e7e6aea3c8ec3877f154c3461e8b3673e97f7ecedbe5a"
"ast 2.4.3 954615157c1d6a382bc27d690d973195e79db7f55e9765ac7c481c60bdb4d383"
"aws-eventstream 1.4.1 ceb6a99c61df4bb00344e54aed0351574beca24f87a0d1487d1d2ed80929ce96"
"aws-partitions 1.1300.0 e3cc87a4ffe875d7326e6b9f5fe696ff9a59632227f3252061dcba1782664924"
"aws-sdk-core 3.263.0 9b6d396ed8b3e5ba19b0640fbdbfa1875b0c485353e1bb836f1e72b403c8892d"
"aws-sdk-ec2 1.663.0 31e886fb9e278d755cde158ad7c951f32da9804d2944364b3b3b936517f79249"
"aws-sdk-ec2instanceconnect 1.81.0 710385e5a29de23c879b259b0fe3f3b3bf0b5d93bc2663b73a1dfc775e396ce4"
"aws-sdk-iam 1.159.0 fa3b4c6d5199da8b21b780d5a226f2e0eaeb1dbd66dd983173d144625d732400"
"aws-sdk-kms 1.138.0 b3b4da50b962faa1333d6072f2eb04d8ad71569b32ee0d639657df3f8be8b37d"
"aws-sdk-s3 1.237.0 1e8a96a5411124d66f85f397bd00a1d6df53da1946725b6d5980d921a8e11191"
"aws-sdk-ssm 1.228.0 dbf4b978bc26071cb2f58a1cc99e7cd2ecae28511791a1525a79d1d62f5daccb"
"aws-sigv4 1.12.1 6973ff95cb0fd0dc58ba26e90e9510a2219525d07620c8babeb70ef831826c00"
"base64 0.3.0 27337aeabad6ffae05c265c450490628ef3ebd4b67be58257393227588f5a97b"
"benchmark 0.5.0 465df122341aedcb81a2a24b4d3bd19b6c67c1530713fd533f3ff034e419236c"
"bindata 2.4.15 e567e4278223e041caf4e623de870b2df8a93479d8f13e2b478bad45e0fbc413"
"builder 3.3.0 497918d2f9dca528fdca4b88d84e4ef4387256d984b8154e9d5d3fe5a9c8835f"
"chunky_png 1.4.0 89d5b31b55c0cf4da3cf89a2b4ebc3178d8abe8cbaf116a1dba95668502fdcfe"
"coderay 1.1.3 dc530018a4684512f8f38143cd2a096c9f02a1fc2459edcfe534787a7fc77d4b"
"concurrent-ruby 1.3.8 b2f1be836e968ccc78ccfce277ea79c72a88633f22306782c16ff23fb415d1e1"
"connection_pool 3.0.2 33fff5ba71a12d2aa26cb72b1db8bba2a1a01823559fb01d29eb74c286e62e0a"
"cookiejar 0.3.4 11b16acfc4baf7a0f463c21a6212005e04e25f5554d4d9f24d97f3492dfda0df"
"crack 1.0.1 ff4a10390cd31d66440b7524eb1841874db86201d5b70032028553130b6d4c7e"
"crass 1.0.8 7a0145c7a2c59f8e7923b3a69ce819c444823a00a5127d805298fea13be24efe"
"csv 3.3.7 15a3f16f6628da8664d455eb634e7f22031bcf53044923caf56975109e71b9f8"
"daemons 1.4.1 8fc76d76faec669feb5e455d72f35bd4c46dc6735e28c420afb822fac1fa9a1d"
"diff-lcs 1.6.2 9ae0d2cba7d4df3075fe8cd8602a8604993efc0dfa934cff568969efb1909962"
"dnsruby 1.74.0 7a83736c768e62b4915e2032ed4b97f9245d515e0e4efa67e424acb218296593"
"docile 1.4.1 96159be799bfa73cdb721b840e9802126e4e03dfc26863db73647204c727f21e"
"domain_name 0.7.20261031 6091f1c2b4781302de49eefef9ebcfbd758b84279898ea8918d0a59fdc5c0cc9"
"drb 2.2.3 0b00d6fdb50995fe4a45dea13663493c841112e4068656854646f418fda13373"
"elftools 1.3.1 9d46fca49a7d5e821b9c80127b19d59e8ce578bfaa17b99c8ff259222686aaf8"
"em-http-request 1.1.7 16fbc72b2a6e20c804c564ac5d12e98668c6fcef8c3b1dd2387dff505f2efdab"
"em-socksify 0.3.3 7d8d08a7a8acc1263173433a6b5540edd80a8a36e35a066b650c929a3a3974ed"
"erubi 1.13.1 a082103b0885dbc5ecf1172fede897f9ebdb745a4b97a5e8dc63953db1ee4ad9"
"factory_bot 6.6.0 1fc1b3b5620ec980a6a27aec1b6ec8c250ca82962e970e8a40f93e8d388d4b89"
"factory_bot_rails 6.5.1 d3cc4851eae4dea8a665ec4a4516895045e710554d2b5ac9e68b94d351bc6d68"
"faker 3.8.0 c147b308df73a90f27a4fc84f18d4c22ef0ad9c2a64b2b61c86fd0ca71753efc"
"faraday 2.15.1 8708154deda739c5e86cc42b74960e23e8491fce0eba9e11639a6a34b1ac288f"
"faraday-net_http 3.5.0 2e7094c34e38754ee048cc3df47376f8657005d9375f8473bce1c3b526a22e36"
"faraday-retry 2.4.0 7b79c48fb7e56526faf247b12d94a680071ff40c9fda7cf1ec1549439ad11ebe"
"faye-websocket 0.12.0 ad9f7dfcd0306d0a13baeee450729657661129af15bb5f38716c242484ab42e1"
"filesize 0.2.0 0f5db8629d628b60857dd8e7b8d52f427e6b7b9dc49265bfda71c0d383cbe79e"
"fivemat 1.3.7 36b96d45cdd6a018fde08222e76aa53f3568f1a594ded3d722aff2ad15f3f45f"
"forwardable 1.4.0 f1cd40cc9812937980e1c76f1aa053660990a7c9b6a98fc37d945468afcce838"
"getoptlong 0.2.1 fd23f07397b994bf9310d4531cfdb4332629a9b8e8c9c457c32b7edf5bf21ba5"
"gssapi 1.3.1 c51cf30842ee39bd93ce7fc33e20405ff8a04cda9dec6092071b61258284aee1"
"gyoku 1.4.0 389d887384c777f271cb9377bb642f20bbe0c633d1ef5af78569d4db53c1a2cd"
"hana 1.3.7 5425db42d651fea08859811c29d20446f16af196308162894db208cac5ce9b0d"
"hashdiff 1.2.1 9c079dbc513dfc8833ab59c0c2d8f230fa28499cc5efb4b8dd276cf931457cd1"
"hashery 2.1.2 d239cc2310401903f6b79d458c2bbef5bf74c46f3f974ae9c1061fb74a404862"
"hrr_rb_ssh 0.4.2 0e9fe9164e61a6618cded66ecd248d6004c87df25e542e6ccb0c508ad2ae26b7"
"http-accept 1.7.0 c626860682bfbb3b46462f8c39cd470fd7b0584f61b3cc9df5b2e9eb9972a126"
"http-cookie 1.1.6 ba4b82be64de61dc281243dac70e3c382c45142f20268ed9276a3670c93feaa9"
"httpclient 2.10.0 8c10f65a5e618b9e1c37dc95fccec9e84953b74748257f65930c68c6f221a4ed"
"i18n 1.15.2 00f9eb62412fe593b2a65a97daa75300d37abb8f7202ec748e94b6d46a9dd1b5"
"ipaddr 1.3.0 a841664ae075a44adce606010bfa68d238f22fbadea50f7f416b23a810d49b72"
"irb 1.18.0 de9454a0703a54704b9811a5ef31a60c86949fbf4013fcf244fabc7c775248e3"
"jmespath 1.6.2 238d774a58723d6c090494c8879b5e9918c19485f7e840f2c1c7532cf84ebcb1"
"jsobfu 0.4.2 d3cfd593d58a4ad19d0ba2892e6aaf110cb3e03b797d51df7b403a9690b690c1"
"json_schemer 2.5.0 2f01fb4cce721a4e08dd068fc2030cffd0702a7f333f1ea2be6e8991f00ae396"
"language_server-protocol 3.17.0.6 5ef2c0c138f8267e1bc631d3328347d354f96724b0af22f2c79516120443b7f0"
"lint_roller 1.1.0 2c0c845b632a7d172cb849cc90c1bce937a28c5c8ccccb50dfd46a485003cc87"
"logger 1.7.0 196edec7cc44b66cfb40f9755ce11b392f21f7967696af15d274dde7edff0203"
"loofah 2.25.3 545f14eef0cc2a7de80df560530d593232b7c07e515c5c4e37532d9cb5b0185c"
"lru_redux 1.1.0 ee71d0ccab164c51de146c27b480a68b3631d5b4297b8ffe8eda1c72de87affb"
"mcp 1.9.0 e4dd0f09ad972abde2cdd8d5b8d828f62fe999ba0e20ce2ab3ae1fbf4662f295"
"memory_profiler 1.1.0 79a17df7980a140c83c469785905409d3027ca614c42c086089d128b805aa8f8"
"metasm 1.0.6 af86e7d0e14df6cb7f60195b77ec55313a83c4ba6c99753a52d6456d1d31ccc8"
"metasploit-concern 5.0.8 55b595ed9f27c79864c1a9013991f1f6bd5701affadbfbfaf714b08b96bda881"
"metasploit-credential 6.0.26 befaad22e477e9a3f05092583e7d48568742aed2aa5fd172503e2e4b8053f381"
"metasploit-model 5.0.8 78ac44b20dfc93d379a0bf72dc0d5372417016419d94f24e8d00c173c18a2fa1"
"metasploit-payloads 2.0.259 d50c1ca3a6ecec4258d7fef4e7706ed9faf3db94e935e8acc92733d715a2fcc4"
"metasploit_data_models 6.0.20 dac4ac7e798cbdc567c811d3011b08eebbf1bc2ea2c052b451b580a8d96ceb8e"
"metasploit_payloads-mettle 1.0.49 e156e351ae7060493cd49869d19725e7468a13998b90c36248e8a39e89823111"
"method_source 1.1.0 181301c9c45b731b4769bc81e8860e72f9161ad7d66dd99103c9ab84f560f5c5"
"mime-types 3.7.0 dcebf61c246f08e15a4de34e386ebe8233791e868564a470c3fe77c00eed5e56"
"mime-types-data 3.2026.1103 cda7af94d895f1fd33e000acea800e6ed31e4c861e3d6c1a27c8b74f9e44dc64"
"mini_portile2 2.8.9 0cd7c7f824e010c072e33f68bc02d85a00aeb6fce05bb4819c03dfd3c140c289"
"minitest 6.0.6 153ea36d1d987a62942382b61075745042a2b3123b1cd48f4c3675af9cc7d6f1"
"mqtt 0.7.0 52c139253b738408133a68ab8d19144a17a5934ad8c0ba6d906f899a9737de3b"
"mustermann 3.1.1 4c6170c7234d5499c345562ba7c7dfe73e1754286dcc1abb053064d66a127198"
"mutex_m 0.3.0 cfcb04ac16b69c4813777022fdceda24e9f798e48092a2b817eb4c0a782b0751"
"nessus_rest 0.1.6 91a16bb9b62105ae573c64bc45186c8133f33c8323eabafe1883d24c5af694aa"
"net-http 0.10.0 1a2ff6e37a05724973c43f2bf7bf105f59c36a4cd0a7e9b1c021a0a566987c27"
"net-imap 0.6.8 eb30bb62227b64a3af6b518b04b2375113d69f68f15de59b0193b07d98acf6d9"
"net-ldap 0.21.0 cbb39e3271e181addcb76da55d2d87074c142e652a2d936cda40a7708be23576"
"net-protocol 0.4.0 f9f90c8c6f64794a45160bf422177a336db12809de3beeeaa26b88fcd2e8c853"
"net-sftp 4.1.1 dc2019e59e3e3552943b576f14cb0201ec55823935b967e10dcda169b04e4573"
"net-smtp 0.5.2 35103cc04d6b2d94632f9928ede07483c24b70b9c0db1f231fea43909b678f3c"
"net-ssh 7.3.8 16bb1fccc4d9a580decdeea8ddb98e8544df29b7e6ac8cb94d4b379cfe4bee9f"
"netrc 0.11.0 de1ce33da8c99ab1d97871726cba75151113f117146becbe45aa85cb3dabee3f"
"nexpose 7.3.0 00fb4e2cd8851bbfa3abf04588193add9cea12abd0d1868731ed291e79ece54b"
"nori 2.9.1 72dd12420ccb3f62c32466c2e4d8ab1cc08ae525c2488f30524be6ee8cb6e606"
"octokit 10.0.0 82e99a539b7637b7e905e6d277bb0c1a4bed56735935cc33db6da7eae49a24e8"
"openssl-cmac 2.1.0 057d711a82dcb57ca259e25b604f49a622987005ceaa98fc6197561b9d01d144"
"openvas-omp 0.0.4 1d899775128c8757f63a8b3372b923469bac64ad246cd96593d89cb64930ae93"
"ostruct 0.6.3 95a2ed4a4bd1d190784e666b47b2d3f078e4a9efda2fccf18f84ddc6538ed912"
"packetfu 2.0.0 484fcf7f3aa98bc1145fe58d93d38369c2fdf8f7f9de145a00eccec82a613a33"
"parallel 1.28.0 33e6de1484baf2524792d178b0913fc8eb94c628d6cfe45599ad4458c638c970"
"parser 3.3.13.0 e02f9b63c2fe05b0c68f692ba4df89b3cb113b663964f75d988fbebfd6c3deca"
"patch_finder 1.0.2 b5908359281b620e0004d48cfcbc6b6860a9c054816f2378ccc196a229d3a9d5"
"pdf-reader 2.14.1 b45a4521c249a394ad7ad9e691bfd46d4d00998cfc4f019e4525afb4963b411b"
"pp 0.6.4 dfcb0fce700c41456265922884f9fe195d7fbb0674a3578e6c0f69588e82b570"
"prettyprint 0.2.1 d555d57ea6d7cf001d4774b693546a6bd88bec1e778ddffb5c60b68ceec4b7d4"
"pry 0.16.1 d92d82c86e7f2dc34beec6d2892d5cf5ea517eea22eed3ceabb38ee62a98accc"
"pry-byebug 3.12.0 594e094ae8a8390a7ad4c7b36ae36e13304ed02664c67417d108dc5f7213d1b7"
"public_suffix 7.0.5 1a8bb08f1bbea19228d3bed6e5ed908d1cb4f7c2726d18bd9cadf60bc676f623"
"rack 3.2.8 1fecc85e463ebc7a2a945fff829ffcd549babeb1556384796fad946c28dc4ec7"
"rack-protection 4.2.1 cf6e2842df8c55f5e4d1a4be015e603e19e9bc3a7178bae58949ccbb58558bac"
"rack-session 2.1.2 595434f8c0c3473ae7d7ac56ecda6cc6dfd9d37c0b2b5255330aa1576967ffe8"
"rack-test 2.3.0 b118d177cc002c572fc1b6fd8d19c9ed5881a36e8d6f689f9e618f9f861241e8"
"rackup 2.3.1 6c79c26753778e90983761d677a48937ee3192b3ffef6bc963c0950f94688868"
"rails-dom-testing 2.3.0 8acc7953a7b911ca44588bf08737bc16719f431a1cc3091a292bca7317925c1d"
"rails-html-sanitizer 1.7.2 a21ef45b7a6639fc8e2282473c547514cb86ae271616162a946bf89148fa2424"
"railties 8.1.4.1 ff2ef4b5a62cbc89811f88be11c776e2ed71b14dd012eae6a494d37994aa9782"
"rainbow 3.1.1 039491aa3a89f42efa1d6dec2fc4e62ede96eb6acd95e52f1ad581182b79bc6a"
"rake 13.4.2 cb825b2bd5f1f8e91ca37bddb4b9aaf345551b4731da62949be002fa89283701"
"rasn1 0.14.0 22a54480d4ca01b44ef290b4739acbbdce615591101c9d7bcb02d42f8934e9e7"
"rb-readline 0.5.5 9e9bd7e198bdef0822c46902f6c592b882c1f9777894a4c3dcf5b320824a8793"
"rdoc 8.1.0 befc37880a5cfd36dcb176c748b5fd5ee39dd3536a75e81824e4972ce230f60a"
"recog 3.1.38 d7daabb735bad0a09f7f9feb2a640ce667ff2676847b025eff5c2068ca707731"
"regexp_parser 2.13.1 5aedb6b7c35688f51e86eef17a15374dfd287c83f4ca644b2c5f3ec50a33b44b"
"reline 0.7.0 5b012d8e55dbf9d450f12bde2cf7d15ff546ae80b3f8f3b30e570d431815583d"
"require_all 3.0.0 937853faa2833388eab551107bf7bf87c6bba6b4800bac5ce469eda7b6a9fed0"
"rest-client 2.1.0 35a6400bdb14fae28596618e312776c158f7ebbb0ccad752ff4fa142bf2747e3"
"rex-arch 0.1.20 c7673fc27797b89367346369936eb0f2853608c3221dc947898bc45f8ade3a2d"
"rex-bin_tools 0.1.17 113e1ceaa80dd135e2e2e5f9e6d57e34e3276f0d376e9058a815408c91dbed3e"
"rex-core 0.1.37 1ad236dc95b0d77a43175de2b13ea4d501f6478fd325991f8dc4e5f80bcc75b1"
"rex-encoder 0.1.10 8a16e2002ea718e3b5c8639f1e5b34a70427bc8f410d1f614c00482f6a5d1d6b"
"rex-exploitation 0.1.44 797947d4e9879e9dcbd20188a4f30597fd5bfaa5f396c1f819faee881173ead2"
"rex-java 0.1.8 f51a73fbd58b615cecf2727173d7c4bc73c8f9b44fd6749e88ad880cfd30b850"
"rex-mime 0.1.12 dbbfe2d1628632897dfa32152e2784b846c1ea5cb8b84e223badbfbbeeec1f90"
"rex-nop 0.1.4 522bf5fef75d65263706dd0a49940f21b8b133f5f009453a5a2ac66fa3978a2e"
"rex-ole 0.1.9 6877bcf19cbc97ad6b04aa3be97d91116cc6783f299dfa9f269b2c7822f526bf"
"rex-powershell 0.1.105 d2b7436e117c9c201338c68db30583d79c2ca2896868c0019a95450049dc5872"
"rex-random_identifier 0.1.21 9a7bca13ccd1219da4172d55e1e4ed7d8bb821bdb393ee789733bdc332b296ab"
"rex-registry 0.1.6 876b5f2b4029282282b6055cfdd0266f17607a1641eaf1ce47719ff166bf7b1e"
"rex-rop_builder 0.1.6 045c022ce3a5873d934d6cb0bf22c803c44b27cdc1593ee597fc1f19972eb144"
"rex-socket 0.1.71 04bb84074f200a76277f4ab4d2b102d1a27e9a8eba57b42c67f53e0e46ad7692"
"rex-sslscan 0.1.13 679f199c01c5da648a3f9ff4a98d9e0c627b52b5e2a8b3114ed8dde447b679a0"
"rex-struct2 0.1.5 2d09cb298d3347f67d8c7718bc740e62e8cd27f79b7c7fda60f7bc290cd817cd"
"rex-text 0.2.64 45815f8f3266106e1905889c5d932cb4d2d9607afec77b533a7ee3bc74b77939"
"rex-zip 0.1.6 8aae5c2fc71d7c95339d398d4a2b67f4757bb4595aefa10885470c11e171db47"
"rexml 3.4.4 19e0a2c3425dfbf2d4fc1189747bdb2f849b6c5e74180401b15734bc97b5d142"
"rinda 0.2.0 bb4566af73c9b78e80bc41202140860e33150ee2a0eacdf6dfe583e1aa0b03fa"
"rkelly-remix 0.0.7 72f870b39931daa49ac1c78ceadeeeaebf0eee7395597afc28c99d6e1395f0bc"
"rspec 3.13.2 206284a08ad798e61f86d7ca3e376718d52c0bc944626b2349266f239f820587"
"rspec-core 3.13.6 a8823c6411667b60a8bca135364351dda34cd55e44ff94c4be4633b37d828b2d"
"rspec-expectations 3.13.5 33a4d3a1d95060aea4c94e9f237030a8f9eae5615e9bd85718fe3a09e4b58836"
"rspec-mocks 3.13.8 086ad3d3d17533f4237643de0b5c42f04b66348c28bf6b9c2d3f4a3b01af1d47"
"rspec-rails 8.0.4 06235692fc0892683d3d34977e081db867434b3a24ae0dd0c6f3516bad4e22df"
"rspec-rerun 1.1.0 722e5ab05aea87e8129d5c56760a1ebebfad1756db8a691d631762c5a6fdc7bf"
"rspec-support 3.13.7 0640e5570872aafefd79867901deeeeb40b0c9875a36b983d85f54fb7381c47c"
"rubocop 1.75.7 23566ebb25263f26020687f8abb8aec049f3e29b6a00bdf0aa9d1db16b558be9"
"rubocop-ast 1.50.0 b9ca88300da0803ee222ad20cdb30494c0a784eed06fdc35d254b06d662788db"
"ruby-macho 4.1.0 23dab37f7de0fe1e14f3bfa73bebc423ae8cd1d4fdb3e5585abc45a841eca920"
"ruby-mysql 4.2.1 9b2f13bf46f3430fd212813506dfaf3c2d38349a75878049f2d98f7f7b770fd0"
"ruby-progressbar 1.13.0 80fc9c47a9b640d6834e0dc7b3c94c9df37f08cb072b7761e4a71e22cff29b33"
"ruby-rc4 0.1.5 00cc40a39d20b53f5459e7ea006a92cf584e9bc275e2a6f7aa1515510e896c03"
"ruby_smb 3.3.25 9030eb66c967a2e41480e41c7dc51cf9930ce11374d325c8b3430f18f9be06c3"
"rubyntlm 0.6.8 054aa45ffcae40db4020d3e41da41f40427aa8733181a2b87751f04ba53ca0d5"
"rubyzip 3.7.0 65c19294da75297a939006f3516deacc33185fbd721ff1954f7a231db6d3e121"
"sawyer 0.9.3 0d0f19298408047037638639fe62f4794483fb04320269169bd41af2bdcf5e41"
"securerandom 0.4.1 cc5193d414a4341b6e225f0cb4446aceca8e50d5e1888743fac16987638ea0b1"
"simplecov 0.18.2 c246183d38e133b5b3205e010b33a492de974dfd25d245a6dcffd01cd77ca5d8"
"simplecov-html 0.13.2 bd0b8e54e7c2d7685927e8d6286466359b6f16b18cb0df47b508e8d73c777246"
"simpleidn 0.2.3 08ce96f03fa1605286be22651ba0fc9c0b2d6272c9b27a260bc88be05b0d2c29"
"sinatra 4.2.1 b7aeb9b11d046b552972ade834f1f9be98b185fa8444480688e3627625377080"
"sshkey 3.0.0 655ba351d6e01a48dfe59d65530af8975c777b8cc57a061770de3228ff2d11cd"
"swagger-blocks 3.0.0 130938b62daf6faad3d00f6c60ebae20411619871f478cc14a265f127579cc2f"
"test-prof 1.6.4 95dd0cab62fde10ce61c41778b925a0def41bd6f58252fab2576b4cfcc25fb1d"
"thor 1.5.0 e3a9e55fe857e44859ce104a84675ab6e8cd59c650a49106a05f55f136425e73"
"tilt 2.9.0 da5735d0280bba96e9a91041bb14aee435ccad5c17b0fa519249ae543d9aa3a5"
"timecop 0.9.11 41284dc6e5041f2184f781ace766f942108c842f8d8c1386a26e6343decc7542"
"timeout 0.6.1 78f57368a7e7bbadec56971f78a3f5ecbcfb59b7fcbb0a3ed6ddc08a5094accb"
"tomlrb 2.0.5 6e9a5e70a94a723842e770fcd14c49867703500d07cd03ebb6c343138a7b4477"
"tsort 0.2.0 9650a793f6859a43b6641671278f79cfead60ac714148aabe4e3f0060480089f"
"ttfunk 1.7.0 2370ba484b1891c70bdcafd3448cfd82a32dd794802d81d720a64c15d3ef2a96"
"tzinfo 2.0.6 8daf828cc77bcf7d63b0e3bdb6caa47e2272dcfaf4fbfe46f8c3a9df087a829b"
"tzinfo-data 1.2026.6 fefda3d5a0f26730d7464f2853ceb021cb2eb1f1f504da2108ea1ce5d5309670"
"unicode-display_width 3.3.0 4b7aa66a4b11db50f6f7e98411215cd0dd10eaecb665d36eec5bcacb3fa0b613"
"unicode-emoji 4.3.0 11c02fa73290378c066bb0562cd4c87d8e1b706fbbe0059ca12746a4244de8ce"
"uri 1.1.2 89292e98eabbef6248b0a0ed5e7e398e152f83f17560023a6d94a7f492b169fb"
"useragent 0.16.11 700e6413ad4bb954bb63547fa098dddf7b0ebe75b40cc6f93b8d54255b173844"
"warden 1.2.9 46684f885d35a69dbb883deabf85a222c8e427a957804719e143005df7a1efd0"
"webmock 3.34.0 72eed29dc8c00148d592acaedaaa6b869e2e397de57dfc8602b84aa834f46b33"
"webrick 1.9.2 beb4a15fc474defed24a3bda4ffd88a490d517c9e4e6118c3edce59e45864131"
"websocket-extensions 0.1.5 1c6ba63092cda343eb53fc657110c71c754c56484aad42578495227d717a8241"
"win32api 0.1.0 e7f1036da370720329bb64f3859638c22bea14ef69ada674e1f7817f81f739d2"
"windows_error 0.1.6 6fcb0addc8c779e4f5ce70f5f65babbf586ce5cfb6e7a63604e611a89d34911b"
"winrm 2.4.2 1dd3377cb9e414097b23718af5640b0bff726889f6cce2542985417c1c78abca"
"with_env 1.1.0 50b3e4f0a6cda8f90d8a6bd87a6261f6c381429abafb161c4c69ad4a0cd0b6e4"
"xdr 3.0.1 032f0dadc1bb72f75d36216bf01e9f63965cbaa98f1cc53b1f07c00866f23b4b"
"xml-simple 1.1.9 d21131e519c86f1a5bc2b6d2d57d46e6998e47f18ed249b25cad86433dbd695d"
"xmlrpc 0.3.4 53a2e08dcff82e58f652c88e1d1ad49467ae341b8a2020339c00315112de5442"
"yard 0.9.45 52e211493f7cb8a3ebf7e104a25a1e73937a3103092545d34cb88fafebb3dc51"
"zeitwerk 2.8.3 2c85125a8467ce069e20123d1e709a08955c9d29c118c25b46b7b7fafdbb92e5"
"hrr_rb_ssh-ed25519 0.4.2 e81e2c7f4b90a80524073deebac9e8bb14c7c6ab13ffe12477c3d42a99dcdad5"
"openssl-ccm 1.3.0 be01742f6cdf479770fae025880fe034f9125fb9c52cfab22ddc8aeb7673a7a7"
"unix-crypt 1.3.2 5c1bb2a67799e84a60d75740699084cc7a2a0791dc5b3f6e9492a080a7784c23"
)

mkdir -p "$GEMS_DIR/gems" "$GEMS_DIR/specifications" "$DOWNLOAD_DIR"
declare -a results=(); failures=0; total_bytes=0

install_pure_gem() {
  local name="$1" ver="$2" sha="$3"
  local gemfile="$name-$ver.gem" cached="$DOWNLOAD_DIR/$name-$ver.gem"
  if [ ! -f "$cached" ] || [ "$(sha256_of "$cached")" != "$sha" ]; then
    curl -fL --retry 3 --connect-timeout 30 -o "$cached.tmp" \
      "https://rubygems.org/gems/$gemfile" || return 1
    [ "$(sha256_of "$cached.tmp")" = "$sha" ] || { echo "SHA no coincide $gemfile"; rm -f "$cached.tmp"; return 1; }
    mv "$cached.tmp" "$cached"
  fi
  local work="$WORK_DIR/puregem-$name-$ver"
  rm -rf "$work"; mkdir -p "$work/data"
  tar -xf "$cached" -C "$work" || return 1
  tar -xzf "$work/data.tar.gz" -C "$work/data" || return 1
  if find "$work/data" -name extconf.rb | grep -q .; then
    echo "$name $ver trae extconf.rb: es nativa, no pura"; return 1
  fi
  local dest="$GEMS_DIR/gems/$name-$ver"
  rm -rf "$dest"; mkdir -p "$dest"
  cp -a "$work/data/." "$dest/"
  "$HOST_RUBY" -ryaml -rzlib -e '
    spec = YAML.unsafe_load(Zlib::GzipReader.open(ARGV[0]).read)
    File.write(ARGV[1], spec.to_ruby)
  ' "$work/metadata.gz" "$GEMS_DIR/specifications/$name-$ver.gemspec" || return 1
  rm -rf "$work"
}

for entry in "${GEMS[@]}"; do
  read -r name ver sha <<< "$entry"
  if install_pure_gem "$name" "$ver" "$sha" >"$WORK_DIR/puregem-$name.log" 2>&1; then
    results+=("OK    $name $ver")
  else
    echo "FALLO $name $ver"; tail -n 20 "$WORK_DIR/puregem-$name.log" | sed 's/^/    | /'
    results+=("FALLO $name $ver"); failures=$((failures + 1))
  fi
done

# license_finder: en el lock viene de GIT (rapid7/LicenseFinder), no de
# rubygems.org. Tarball del commit fijado, SHA-256 fijado.
LF_REV="2b1aefcfd6d0745d17843050c1c89f973c1fa98c"
LF_SHA="4cfc61ff1b91174f3dbe6a629a40576187ef0b85c6f67a23ccb402bf11cf0106"
fetch_and_extract "license_finder-$LF_REV.tar.gz" \
  "https://github.com/rapid7/LicenseFinder/archive/$LF_REV.tar.gz" \
  "$LF_SHA" "LicenseFinder-$LF_REV"
LF_DEST="$GEMS_DIR/gems/license_finder-7.2.1"
rm -rf "$LF_DEST"; mkdir -p "$LF_DEST"
cp -a "$SRC_DIR/." "$LF_DEST/"
rm -rf "$LF_DEST/features" "$LF_DEST/spec" "$LF_DEST/test"  # fixtures con symlink ciclico
cp "$LF_DEST/license_finder.gemspec" "$GEMS_DIR/specifications/license_finder-7.2.1.gemspec"
results+=("OK    license_finder 7.2.1 (git $LF_REV)")

printf '%s\n' "${results[@]}" | tee "$GEMS_DIR/BUILD-RESULTS.txt"
count="$(find "$GEMS_DIR/gems" -mindepth 1 -maxdepth 1 -type d | wc -l)"
size="$(du -sb "$GEMS_DIR" | awk '{print $1}')"
cat > "$GEMS_DIR/COMPAT.txt" <<EOF
componente: msf-gems-pure
metasploit: 6.5.14
ruby: 3.4.13 (serie fijada por MSF)
abi: arm64-v8a (gemas puras, independientes de ABI)
min_api: $ANDROID_API
gemas: $count
tamano_bytes: $size
EOF
echo "msf-gems-pure: $count gemas, $size bytes, $failures fallos"
[ "$failures" = 0 ]
