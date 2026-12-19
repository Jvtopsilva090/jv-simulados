package br.com.jvsimulados.service;

import br.com.jvsimulados.data.Database;

import java.sql.*;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.*;

/** Wrong answers become due after 1, 7 and 30 days as review exams are passed. */
public final class ReviewService {
    private final Database db;
    private final Clock clock;
    public ReviewService(Database db){this(db,Clock.systemUTC());}
    public ReviewService(Database db,Clock clock){this.db=db;this.clock=clock;}

    public void seedLegacy() throws SQLException {
        String sql="SELECT i.question_id,COALESCE(i.selected_position,i.answer_index),COALESCE(i.correct_position_snapshot,i.answer_snapshot),q.is_void,e.finished_at,i.marked FROM exam_items i JOIN exams e ON e.id=i.exam_id JOIN questions q ON q.id=i.question_id WHERE e.status='FINISHED' ORDER BY e.finished_at DESC,e.id DESC";
        Set<Long> seen=new HashSet<>();
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery(sql);
            PreparedStatement insert=c.prepareStatement("INSERT OR IGNORE INTO review_schedule(question_id,stage,due_at,last_result,updated_at) VALUES(?,1,?,'WRONG',?)")){
            while(rs.next()){
                long id=rs.getLong(1);if(!seen.add(id))continue;
                int selected=rs.getInt(2);boolean answered=!rs.wasNull();
                int answer=rs.getInt(3);boolean hasAnswer=!rs.wasNull();
                boolean marked=rs.getInt(6)==1;
                if(rs.getInt(4)==1||(!marked&&(!answered||!hasAnswer||selected==answer)))continue;
                Instant finished=Instant.parse(rs.getString(5));
                boolean wrong=answered&&hasAnswer&&selected!=answer;
                insert.setLong(1,id);insert.setString(2,wrong?finished.plus(Duration.ofDays(1)).toString():finished.toString());
                insert.setString(3,finished.toString());insert.addBatch();
            }
            insert.executeBatch();
        }
    }

    public Map<String,Object> summary() throws SQLException {
        Instant now=clock.instant();List<Map<String,Object>> due=new ArrayList<>(),all=new ArrayList<>();
        int active=0,mastered=0;
        String sql="SELECT r.question_id,r.stage,r.due_at,r.last_result,q.statement,s.name,q.topic FROM review_schedule r JOIN questions q ON q.id=r.question_id JOIN subjects s ON s.id=q.subject_id WHERE q.review_status='VERIFIED' AND q.is_void=0 ORDER BY r.due_at";
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery(sql)){
            while(rs.next()){
                int stage=rs.getInt(2);if(stage==0){mastered++;continue;}active++;
                Instant at=Instant.parse(rs.getString(3));
                Map<String,Object> row=new LinkedHashMap<>();row.put("id",rs.getLong(1));row.put("stage",stage);
                row.put("dueAt",rs.getString(3));row.put("statement",rs.getString(5));
                row.put("subject",rs.getString(6));row.put("topic",rs.getString(7));
                all.add(row);if(!at.isAfter(now))due.add(row);
            }
        }
        List<Map<String,Object>> weak=new ArrayList<>();
        String aggregate="SELECT s.name,q.topic,COUNT(*) total,SUM(CASE WHEN COALESCE(i.selected_position,i.answer_index) IS NOT NULL AND COALESCE(i.selected_position,i.answer_index)<>COALESCE(i.correct_position_snapshot,i.answer_snapshot) THEN 1 ELSE 0 END) wrong FROM exam_items i JOIN exams e ON e.id=i.exam_id JOIN questions q ON q.id=i.question_id JOIN subjects s ON s.id=q.subject_id WHERE e.status='FINISHED' AND q.is_void=0 GROUP BY s.name,q.topic ORDER BY wrong DESC,total DESC LIMIT 8";
        try(Connection c=db.connect();Statement s=c.createStatement();ResultSet rs=s.executeQuery(aggregate)){
            while(rs.next()){
                int total=rs.getInt(3),wrong=rs.getInt(4);if(wrong==0)continue;
                weak.add(Map.of("subject",rs.getString(1),"topic",rs.getString(2),"total",total,"wrong",wrong,
                        "percent",Math.round(1000.0*wrong/total)/10.0));
            }
        }
        return Map.of("active",active,"mastered",mastered,"due",due,"all",all,"dueCount",due.size(),"weakTopics",weak);
    }
}
