package net.lab1024.sa.admin.module.business.user;

import net.lab1024.sa.admin.util.AdminRequestUtil;
import net.lab1024.sa.base.common.domain.ResponseDTO;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;

import javax.sql.DataSource;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.stream.ImageInputStream;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.*;

@RestController
@ConditionalOnProperty(name = "local.shop.enabled", havingValue = "true")
@RequestMapping("/localShop")
public class LocalShopController {
    private static final List<String> AD_SLOTS = Arrays.asList("splash","banner","stream","popup","floating");
    private final JdbcTemplate db;

    public LocalShopController(@Qualifier("masterDataSource") DataSource source) {
        db = new JdbcTemplate(source);
    }

    private boolean admin() {
        return Boolean.TRUE.equals(AdminRequestUtil.getRequestUser().getAdministratorFlag());
    }

    @GetMapping("/summary")
    public ResponseDTO<Map<String, Object>> summary() {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        Map<String, Object> result = new HashMap<>();
        result.put("catalog", db.queryForList("SELECT g.*, COALESCE(SUM(b.quantity),0) AS stock FROM local_gift g LEFT JOIN local_bag b ON b.slot=g.slot GROUP BY g.slot ORDER BY g.slot"));
        result.put("members", db.queryForList("SELECT user_id AS uid,nickname,avatar,vip_expire_time AS expiry, IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0) AS active FROM oc_user ORDER BY user_id"));
        result.put("media", db.queryForList("SELECT media_id AS media,owner_id AS uid,target,created_at AS posted FROM local_media WHERE target IN ('avatar','post') AND photo IS NOT NULL ORDER BY created_at DESC LIMIT 60"));
        result.put("orders", db.queryForList("SELECT sender,recipient,body,gift_cost AS price,created_at AS sent FROM local_message WHERE gift_cost>0 ORDER BY id DESC LIMIT 100"));
        result.put("sms",db.queryForList("SELECT id,masked,state,created FROM local_sms_log ORDER BY id DESC LIMIT 100"));
        result.put("rules",db.queryForList("SELECT `key` AS rule,title,value AS amount FROM oc_custom_config WHERE `key` IN "+RULES+" ORDER BY id"));
        result.put("ads",db.queryForList(
            "SELECT p.*,p.duration AS seconds,p.daily_cap AS dailyCap,p.vip_free AS vipFree,f.title AS label,f.enabled,"+
            "m.media_id AS media,COALESCE(r.views,0) AS impressions,COALESCE(r.clicks,0) AS clicks,"+
            "COALESCE(r.todayViews,0) AS todayViews,COALESCE(r.todayClicks,0) AS todayClicks,"+
            "CASE WHEN m.media_id IS NULL THEN '待上传' WHEN f.enabled=0 THEN '广告位关闭' WHEN p.active=0 THEN '暂停' "+
            "WHEN p.starts>UNIX_TIMESTAMP() THEN '待上线' WHEN p.ends<>0 AND p.ends<=UNIX_TIMESTAMP() THEN '已结束' ELSE '投放中' END AS phase "+
            "FROM local_ad_plan p JOIN local_feature f ON f.feature=p.slot "+
            "LEFT JOIN local_media m ON m.target=p.slot AND m.ref_id=p.pos "+
            "LEFT JOIN (SELECT slot,pos,COUNT(viewed) AS views,COUNT(clicked) AS clicks,"+
            "COUNT(IF(day_no=FLOOR((UNIX_TIMESTAMP()+28800)/86400),viewed,NULL)) AS todayViews,"+
            "COUNT(IF(day_no=FLOOR((UNIX_TIMESTAMP()+28800)/86400),clicked,NULL)) AS todayClicks "+
            "FROM local_ad_view WHERE tracking=1 GROUP BY slot,pos) r ON r.slot=p.slot AND r.pos=p.pos "+
            "ORDER BY p.slot DESC,p.pos"));
        result.put("features",db.queryForList("SELECT feature,title,enabled FROM local_feature ORDER BY feature"));
        result.put("posts",db.queryForList("SELECT activity_id AS id,user_id AS uid,content,CAST(is_hidden AS UNSIGNED) AS hidden FROM oc_activity ORDER BY activity_id DESC LIMIT 200"));
        result.put("cases", db.queryForList("SELECT id,owner,peer,kind,note,state,reply,created FROM local_case ORDER BY state='pending' DESC,id DESC LIMIT 500"));
        result.put("invites", db.queryForList("SELECT uid,inviter,bound FROM local_invite WHERE inviter IS NOT NULL ORDER BY bound DESC"));
        result.put("notices", db.queryForList("SELECT id,body,active,created FROM local_notice ORDER BY id DESC LIMIT 100"));
        result.put("overview", db.queryForMap("SELECT (SELECT COUNT(*) FROM oc_user) AS users,(SELECT COUNT(*) FROM local_case WHERE state='pending') AS pending,(SELECT COUNT(*) FROM local_invite WHERE inviter IS NOT NULL) AS invited,(SELECT COUNT(*) FROM local_call WHERE state='connected') AS calls"));
        result.put("recharges", db.queryForList("SELECT l.id,l.user_id AS uid,l.amount,r.channel,r.yuan,DATE_FORMAT(l.created_at,'%Y-%m-%d %H:%i') AS stamp FROM local_recharge r JOIN local_ledger l ON l.id=r.ledger_id ORDER BY l.id DESC LIMIT 100"));
        result.put("profiles", db.queryForList("SELECT u.user_id AS uid,u.nickname,i.live_city AS city,i.height,i.weight,i.profession,TIMESTAMPDIFF(YEAR,NULLIF(i.birthday,''),CURDATE()) AS age FROM oc_user u JOIN oc_user_info i ON u.user_id=i.user_id ORDER BY u.user_id DESC"));
        result.put("calls", db.queryForList("SELECT caller,callee,mode,state,started_at AS started,TIMESTAMPDIFF(SECOND,connected_at,COALESCE(ended_at,NOW())) AS seconds FROM local_call ORDER BY started_at DESC LIMIT 100"));
        result.put("deliveries", db.queryForList("SELECT recipient,kind,state,attempts,created_at AS created FROM local_delivery ORDER BY id DESC LIMIT 100"));
        return ResponseDTO.ok(result);
    }

    @GetMapping("/adReport")
    public ResponseDTO<List<Map<String,Object>>> adReport(@RequestParam String start,@RequestParam String end,
            @RequestParam(defaultValue="") String slot,@RequestParam(required=false) Integer pos,
            @RequestParam(defaultValue="detail") String groupBy) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        if ((!slot.isEmpty() && !AD_SLOTS.contains(slot)) || (pos!=null && (slot.isEmpty() || pos<1)))
            return ResponseDTO.userErrorParam("请选择有效的广告位和计划");
        long first,last;
        try {
            first=LocalDate.parse(start).toEpochDay();
            last=LocalDate.parse(end).toEpochDay();
        } catch (DateTimeParseException e) {
            return ResponseDTO.userErrorParam("日期格式应为 YYYY-MM-DD");
        }
        if (first<0 || last<first || last-first>=366)
            return ResponseDTO.userErrorParam("请选择连续 1 至 366 天");
        String groups;
        switch (groupBy) {
            case "date": groups="day_no"; break;
            case "slot": groups="slot"; break;
            case "plan": groups="slot,pos"; break;
            case "detail": groups="day_no,slot,pos"; break;
            default: return ResponseDTO.userErrorParam("报表维度无效");
        }
        List<Object> args=new ArrayList<>(Arrays.asList(first,last));
        String where=" WHERE tracking=1 AND viewed IS NOT NULL AND day_no BETWEEN ? AND ?";
        if (!slot.isEmpty()) { where+=" AND slot=?"; args.add(slot); }
        if (pos!=null) { where+=" AND pos=?"; args.add(pos); }
        List<Map<String,Object>> rows=db.queryForList("SELECT "+groups+
            ",COUNT(*) AS impressions,COUNT(clicked) AS clicks FROM local_ad_view"+where+
            " GROUP BY "+groups+" ORDER BY "+groups.replace("day_no","day_no DESC")+" LIMIT 10001",args.toArray());
        if (rows.size()>10000) return ResponseDTO.userErrorParam("结果超过一万行，请缩小范围或切换汇总维度");
        for (Map<String,Object> row:rows) {
            Number day=(Number)row.remove("day_no");
            if (day!=null) row.put("date",LocalDate.ofEpochDay(day.longValue()).toString());
        }
        return ResponseDTO.ok(rows);
    }

    @GetMapping("/photo/{id}")
    public ResponseDTO<String> photo(@PathVariable String id) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        List<byte[]> rows = db.queryForList("SELECT photo FROM local_media WHERE media_id=? AND target IN ('avatar','post','splash','banner','stream','popup','floating') AND photo IS NOT NULL",byte[].class,id);
        if (rows.isEmpty()) return ResponseDTO.userErrorParam("图片不可用");
        return ResponseDTO.ok("data:image/jpeg;base64," + Base64.getEncoder().encodeToString(rows.get(0)));
    }

    @PostMapping("/avatar")
    public ResponseDTO<String> avatar(@RequestParam int uid, @RequestParam MultipartFile file) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        return storeImage(uid,file,null);
    }

    @PostMapping("/ad")
    public ResponseDTO<String> ad(@RequestParam String slot,@RequestParam String caption,
            @RequestParam String destination,@RequestParam int seconds,
            @RequestParam(defaultValue="1") int pos, @RequestParam(defaultValue="0") int revision,
            @RequestParam(defaultValue="1") int active, @RequestParam(defaultValue="1") int weight,
            @RequestParam(defaultValue="0") int dailyCap, @RequestParam(defaultValue="0") int vipFree,
            @RequestParam(defaultValue="1") int tracking, @RequestParam(defaultValue="0") long starts,
            @RequestParam(defaultValue="0") long ends, @RequestParam(required=false) MultipartFile file) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        if (!AD_SLOTS.contains(slot) || caption.length()>40 || pos<1 ||
            !Arrays.asList("none","feed","inbox","mine").contains(destination) ||
            seconds<1 || seconds>(("splash".equals(slot) || "popup".equals(slot))?10:120) || weight<1 || weight>10000 ||
            dailyCap<0 || dailyCap>10000 || starts<0 || ends<0 || (ends!=0 && ends<=starts) ||
            starts>253402300799L || ends>253402300799L ||
            !Arrays.asList(0,1).containsAll(Arrays.asList(active,vipFree,tracking)))
            return ResponseDTO.userErrorParam("请检查广告参数和起止时间");
        String conflict="计划已变更，请刷新后再保存";
        java.util.function.BooleanSupplier save=()->{
            if(revision==-1) {
                return db.update("INSERT IGNORE INTO local_ad_plan(slot,pos,caption,destination,duration,active,starts,ends,weight,daily_cap,vip_free,tracking) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                    slot,pos,caption.trim(),destination,seconds,active,starts,ends,weight,dailyCap,vipFree,tracking)==1;
            }
            return db.update("UPDATE local_ad_plan SET caption=?,destination=?,duration=?,active=?,starts=?,ends=?,weight=?,daily_cap=?,vip_free=?,tracking=?,revision=revision+1 WHERE slot=? AND pos=? AND revision=?",
                caption.trim(),destination,seconds,active,starts,ends,weight,dailyCap,vipFree,tracking,slot,pos,revision)==1;
        };
        if (file==null) {
            if (db.queryForList("SELECT media_id FROM local_media WHERE target=? AND ref_id=? AND photo IS NOT NULL",slot,pos).isEmpty())
                return ResponseDTO.userErrorParam("请先上传广告图");
            return save.getAsBoolean()?ResponseDTO.ok("已保存"):ResponseDTO.userErrorParam(conflict);
        }
        return storeImage(0,file,(key,bytes)->{
            if (!save.getAsBoolean()) return ResponseDTO.userErrorParam(conflict);
            db.update("INSERT INTO local_media(media_id,owner_id,target,ref_id,photo) VALUES (?,0,?,?,?) ON DUPLICATE KEY UPDATE media_id=VALUES(media_id),photo=VALUES(photo),created_at=NOW()",key,slot,pos,bytes);
            return ResponseDTO.ok(key);
        });
    }

    private ResponseDTO<String> storeImage(int uid, MultipartFile file, java.util.function.BiFunction<String,byte[],ResponseDTO<String>> ad) {
        if (file.isEmpty() || file.getSize() > 5242880) return ResponseDTO.userErrorParam("图片不能超过 5 MB");
        try (java.io.InputStream source = file.getInputStream();
             ImageInputStream input = ImageIO.createImageInputStream(source)) {
            Iterator<ImageReader> readers = ImageIO.getImageReaders(input);
            if (!readers.hasNext()) return ResponseDTO.userErrorParam("无效图片");
            ImageReader reader = readers.next();
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            try {
                reader.setInput(input);
                if (!Arrays.asList("png","jpeg").contains(reader.getFormatName().toLowerCase(Locale.ROOT)))
                    return ResponseDTO.userErrorParam("请选择 JPEG 或 PNG");
                int width=reader.getWidth(0), height=reader.getHeight(0);
                if (width>8192 || height>8192 || (long)width*height>20000000)
                    return ResponseDTO.userErrorParam("图片尺寸过大");
                double scale=Math.min(1.0,1920.0/Math.max(width,height));
                BufferedImage rgb = new BufferedImage(ad==null?512:Math.max(1,(int)(width*scale)),
                        ad==null?512:Math.max(1,(int)(height*scale)),BufferedImage.TYPE_INT_RGB);
                java.awt.Graphics g = rgb.getGraphics();
                int size = Math.min(width,height);
                try {
                    BufferedImage image=reader.read(0);
                    if (ad==null) image=image.getSubimage((width-size)/2,(height-size)/2,size,size);
                    g.drawImage(image,0,0,rgb.getWidth(),rgb.getHeight(),java.awt.Color.WHITE,null);
                } finally { g.dispose(); }
                ImageIO.write(rgb,"jpeg",output);
            } finally { reader.dispose(); }
            String key = UUID.randomUUID().toString();
            TransactionTemplate tx = new TransactionTemplate(new DataSourceTransactionManager(db.getDataSource()));
            return tx.execute(status -> {
                if (ad!=null) return ad.apply(key,output.toByteArray());
                if (db.update("UPDATE oc_user SET avatar=? WHERE user_id=?",key,uid)!=1)
                    return ResponseDTO.userErrorParam("用户不存在");
                db.update("INSERT INTO local_media(media_id,owner_id,target,photo) VALUES (?,?,'avatar',?)",key,uid,output.toByteArray());
                return ResponseDTO.ok(key);
            });
        } catch (IOException e) {
            return ResponseDTO.userErrorParam("无法读取图片");
        }
    }

    private static final String RULES = "('local.initial','local.daily','local.member','local.pack800','local.pack1710','local.pack5220','local.pack11880','local.pack26820','local.pack53820','local.pack115200','local.pack268920','local.pack449820')";

    public static class Change {
        public String rule, amount, previous;
        public Integer slot, price, enabled, premium, uid;
        public Long expiry, caseId, noticeId;
        public String decision, reply, notice, feature;
        public Integer postId;
        public String media;
    }

    @PostMapping("/change")
    public ResponseDTO<String> change(@RequestBody Change form) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        int count;
        if(form.rule!=null) {
            if(form.amount==null || !form.amount.matches("0|[1-9][0-9]{0,4}|100000") ||
               (form.amount.equals("0") && Arrays.asList("local.daily","local.member").contains(form.rule)))
                return ResponseDTO.userErrorParam("请输入范围内的整数，签到至少为 1");
            count=db.update("UPDATE oc_custom_config SET value=?,updated_at=UNIX_TIMESTAMP() WHERE `key`=? AND `key` IN "+RULES+" AND value=?",
                    form.amount,form.rule,form.previous);
            if(count==0) return ResponseDTO.userErrorParam("配置已变化，请刷新后再保存");
        } else if(form.feature!=null || form.postId!=null) {
            if(!Arrays.asList(0,1).contains(form.enabled)) return ResponseDTO.userErrorParam("状态无效");
            if(form.enabled==1 && AD_SLOTS.contains(form.feature) &&
                    db.queryForList("SELECT media_id FROM local_media WHERE target=? AND photo IS NOT NULL",form.feature).isEmpty())
                return ResponseDTO.userErrorParam("请先在广告管理上传素材");
            if(form.feature!=null) count=db.update("UPDATE local_feature SET enabled=? WHERE feature=?",form.enabled,form.feature);
            else count=db.update("UPDATE oc_activity SET is_hidden=? WHERE activity_id=?",1-form.enabled,form.postId);
        } else if (form.caseId != null) {
            if (!Arrays.asList("approved","rejected").contains(form.decision) || form.reply==null || form.reply.trim().isEmpty() || form.reply.length()>200)
                return ResponseDTO.userErrorParam("请选择处理结果并填写回复");
            count=db.update("UPDATE local_case SET state=?,reply=?,reviewed=NOW() WHERE id=? AND state='pending'",form.decision,form.reply.trim(),form.caseId);
            if (count==0) return ResponseDTO.userErrorParam("工单已处理或不存在，请刷新");
        } else if (form.noticeId != null) {
            count=db.update("UPDATE local_notice SET active=0 WHERE id=? AND active=1",form.noticeId);
        } else if (form.notice != null) {
            if (form.notice.trim().isEmpty() || form.notice.length()>300) return ResponseDTO.userErrorParam("请输入1至300字公告");
            count=db.update("INSERT INTO local_notice(body) VALUES (?)",form.notice.trim());
        } else if (form.media != null) {
            count = db.update("UPDATE local_media m LEFT JOIN oc_user u ON u.user_id=m.owner_id AND u.avatar=? AND m.target='avatar' SET m.photo=NULL,u.avatar='' WHERE m.media_id=? AND m.target IN ('avatar','post') AND m.photo IS NOT NULL",form.media,form.media);
        } else if (form.uid != null && form.expiry != null) {
            if (form.expiry != 0 && (form.expiry <= System.currentTimeMillis()/1000 || form.expiry > 4102444800L))
                return ResponseDTO.userErrorParam("请选择未来的有效时间");
            count = db.update("UPDATE oc_user SET vip=?,vip_expire_time=? WHERE user_id=?",form.expiry>0?1:0,form.expiry,form.uid);
        } else {
            if (form.slot == null || form.price == null || form.price < 1 || form.price > 100000 ||
                !Arrays.asList(0,1).contains(form.enabled) || !Arrays.asList(0,1).contains(form.premium))
                return ResponseDTO.userErrorParam("商品配置错误");
            count = db.update("UPDATE local_gift SET price=?,enabled=?,premium=? WHERE slot=?",form.price,form.enabled,form.premium,form.slot);
        }
        return count>0 ? ResponseDTO.ok("已保存") : ResponseDTO.userErrorParam("记录不存在");
    }

    private int pageNo(Integer page) {
        return page == null || page < 1 ? 1 : page;
    }

    private int pageSize(Integer pageSize) {
        if (pageSize == null || pageSize < 1) return 20;
        return Math.min(pageSize, 100);
    }

    private ResponseDTO<Map<String, Object>> pageResult(String countSql, String listSql, List<Object> args, Integer page, Integer pageSize) {
        int size = pageSize(pageSize);
        int current = pageNo(page);
        Long total = db.queryForObject(countSql, Long.class, args.toArray());
        if (total == null) total = 0L;
        List<Object> pageArgs = new ArrayList<>(args);
        pageArgs.add(size);
        pageArgs.add((current - 1) * size);
        List<Map<String, Object>> items = db.queryForList(listSql + " LIMIT ? OFFSET ?", pageArgs.toArray());
        Map<String, Object> result = new HashMap<>();
        result.put("items", items);
        result.put("total", total);
        result.put("page", current);
        result.put("pageSize", size);
        result.put("hasMore", (long) current * size < total);
        return ResponseDTO.ok(result);
    }

    private void addRange(StringBuilder where, List<Object> args, String column, String from, String to) {
        if (from != null && !from.isBlank()) {
            where.append(" AND ").append(column).append(" >= ?");
            args.add(from + " 00:00:00");
        }
        if (to != null && !to.isBlank()) {
            where.append(" AND ").append(column).append(" < DATE_ADD(?, INTERVAL 1 DAY)");
            args.add(to);
        }
    }

    @GetMapping("/cases")
    public ResponseDTO<Map<String, Object>> cases(@RequestParam(required = false) Integer page,
                                                  @RequestParam(required = false) Integer pageSize,
                                                  @RequestParam(required = false) String kind,
                                                  @RequestParam(required = false) String state) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        if (kind != null && !kind.isBlank()) { where.append(" AND kind=?"); args.add(kind); }
        if (state != null && !state.isBlank()) { where.append(" AND state=?"); args.add(state); }
        return pageResult(
            "SELECT COUNT(*) FROM local_case" + where,
            "SELECT id,owner,peer,kind,note,state,reply,created FROM local_case" + where + " ORDER BY state='pending' DESC,id DESC",
            args, page, pageSize);
    }

    @GetMapping("/media")
    public ResponseDTO<Map<String, Object>> media(@RequestParam(required = false) Integer page,
                                                 @RequestParam(required = false) Integer pageSize,
                                                 @RequestParam(required = false) String target) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE target IN ('avatar','post') AND photo IS NOT NULL");
        List<Object> args = new ArrayList<>();
        if (target != null && !target.isBlank()) {
            if (!Arrays.asList("avatar", "post").contains(target)) return ResponseDTO.userErrorParam("图片类型无效");
            where.append(" AND target=?");
            args.add(target);
        }
        return pageResult(
            "SELECT COUNT(*) FROM local_media" + where,
            "SELECT media_id AS media,owner_id AS uid,target,created_at AS posted FROM local_media" + where + " ORDER BY created_at DESC",
            args, page, pageSize);
    }

    @GetMapping("/posts")
    public ResponseDTO<Map<String, Object>> posts(@RequestParam(required = false) Integer page,
                                                 @RequestParam(required = false) Integer pageSize,
                                                 @RequestParam(required = false) Integer hidden,
                                                 @RequestParam(required = false) Integer uid) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        if (hidden != null) { where.append(" AND is_hidden=?"); args.add(hidden); }
        if (uid != null) { where.append(" AND user_id=?"); args.add(uid); }
        return pageResult(
            "SELECT COUNT(*) FROM oc_activity" + where,
            "SELECT activity_id AS id,user_id AS uid,content,CAST(is_hidden AS UNSIGNED) AS hidden FROM oc_activity" + where + " ORDER BY activity_id DESC",
            args, page, pageSize);
    }

    @GetMapping("/orders")
    public ResponseDTO<Map<String, Object>> orders(@RequestParam(required = false) Integer page,
                                                  @RequestParam(required = false) Integer pageSize,
                                                  @RequestParam(required = false) String from,
                                                  @RequestParam(required = false) String to) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE gift_cost>0");
        List<Object> args = new ArrayList<>();
        addRange(where, args, "created_at", from, to);
        return pageResult(
            "SELECT COUNT(*) FROM local_message" + where,
            "SELECT sender,recipient,body,gift_cost AS price,created_at AS sent FROM local_message" + where + " ORDER BY id DESC",
            args, page, pageSize);
    }

    @GetMapping("/recharges")
    public ResponseDTO<Map<String, Object>> recharges(@RequestParam(required = false) Integer page,
                                                     @RequestParam(required = false) Integer pageSize,
                                                     @RequestParam(required = false) String from,
                                                     @RequestParam(required = false) String to) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        addRange(where, args, "l.created_at", from, to);
        String base = " FROM local_recharge r JOIN local_ledger l ON l.id=r.ledger_id" + where;
        return pageResult(
            "SELECT COUNT(*)" + base,
            "SELECT l.id,l.user_id AS uid,l.amount,l.kind,r.channel,r.yuan,DATE_FORMAT(l.created_at,'%Y-%m-%d %H:%i') AS stamp" + base + " ORDER BY l.id DESC",
            args, page, pageSize);
    }

    @GetMapping("/calls")
    public ResponseDTO<Map<String, Object>> calls(@RequestParam(required = false) Integer page,
                                                 @RequestParam(required = false) Integer pageSize,
                                                 @RequestParam(required = false) String from,
                                                 @RequestParam(required = false) String to) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        addRange(where, args, "started_at", from, to);
        return pageResult(
            "SELECT COUNT(*) FROM local_call" + where,
            "SELECT caller,callee,mode,state,started_at AS started,TIMESTAMPDIFF(SECOND,connected_at,COALESCE(ended_at,NOW())) AS seconds FROM local_call" + where + " ORDER BY started_at DESC",
            args, page, pageSize);
    }

    @GetMapping("/sms")
    public ResponseDTO<Map<String, Object>> sms(@RequestParam(required = false) Integer page,
                                               @RequestParam(required = false) Integer pageSize,
                                               @RequestParam(required = false) String from,
                                               @RequestParam(required = false) String to) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        addRange(where, args, "created", from, to);
        return pageResult(
            "SELECT COUNT(*) FROM local_sms_log" + where,
            "SELECT id,masked,state,created FROM local_sms_log" + where + " ORDER BY id DESC",
            args, page, pageSize);
    }

    @GetMapping("/members")
    public ResponseDTO<Map<String, Object>> members(@RequestParam(required = false) Integer page,
                                                   @RequestParam(required = false) Integer pageSize,
                                                   @RequestParam(required = false) Integer active,
                                                   @RequestParam(required = false) String keyword) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        if (active != null) {
            where.append(" AND IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0)=?");
            args.add(active);
        }
        if (keyword != null && !keyword.isBlank()) {
            where.append(" AND (nickname LIKE ? OR CAST(user_id AS CHAR)=?)");
            args.add("%" + keyword.trim() + "%");
            args.add(keyword.trim());
        }
        return pageResult(
            "SELECT COUNT(*) FROM oc_user" + where,
            "SELECT user_id AS uid,nickname,avatar,vip_expire_time AS expiry, IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0) AS active FROM oc_user" + where + " ORDER BY user_id",
            args, page, pageSize);
    }

    @GetMapping("/overview")
    public ResponseDTO<Map<String, Object>> overview() {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        return ResponseDTO.ok(db.queryForMap("SELECT (SELECT COUNT(*) FROM oc_user) AS users,(SELECT COUNT(*) FROM local_case WHERE state='pending') AS pending,(SELECT COUNT(*) FROM local_invite WHERE inviter IS NOT NULL) AS invited,(SELECT COUNT(*) FROM local_call WHERE state='connected') AS calls"));
    }

    @GetMapping("/ledger")
    public ResponseDTO<Map<String, Object>> ledger(@RequestParam(required = false) Integer page,
                                                  @RequestParam(required = false) Integer pageSize,
                                                  @RequestParam(required = false) String kind,
                                                  @RequestParam(required = false) Integer uid) {
        if (!admin()) return ResponseDTO.userErrorParam("仅限管理员");
        StringBuilder where = new StringBuilder(" WHERE 1=1");
        List<Object> args = new ArrayList<>();
        if (kind != null && !kind.isBlank()) { where.append(" AND kind=?"); args.add(kind); }
        if (uid != null) { where.append(" AND user_id=?"); args.add(uid); }
        return pageResult(
            "SELECT COUNT(*) FROM local_ledger" + where,
            "SELECT id,user_id AS uid,kind,amount,request_id AS ref,DATE_FORMAT(created_at,'%Y-%m-%d %H:%i') AS stamp FROM local_ledger" + where + " ORDER BY id DESC",
            args, page, pageSize);
    }

}
